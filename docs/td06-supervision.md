# TD 6 · Superviser avec Azure Monitor et Prometheus

**Durée** : 2 h · **Coût** : 0,25 à 0,45 € · **Cours** : partie 8 (signaux, Azure Monitor, KQL, Prometheus, alertes)

## Objectifs

- Déployer une pile **Prometheus + Grafana** et superviser deux VM.
- Écrire des requêtes **PromQL** et une **règle d'alerte**.
- Utiliser les **métriques de plateforme** et les **alertes** d'Azure Monitor.
- Interroger des journaux en **KQL** (si Log Analytics est disponible).

```mermaid
graph LR
    subgraph vnet [VNet td06 · 10.60.0.0/16]
      MON[vm-mon · $VM_SIZE_MEM<br/>Prometheus · Grafana · node_exporter]
      APP[vm-app · $VM_SIZE<br/>node_exporter :9100]
    end
    MON -->|scrape 15 s| APP
    P[Votre poste] -->|3000 Grafana, 9090 Prometheus<br/>depuis votre IP| MON
    AZ[Azure Monitor] -. métriques de plateforme .-> MON & APP
```

## 1. Les deux VM (15 min)

!!! warning "Quota de vCPU"
    Ce TD utilise deux VM : `$VM_SIZE_MEM` (au moins 4 Go) et `$VM_SIZE`. Vérifiez votre quota (`bash scripts/audit.sh`, section 6) et supprimez les VM restantes des TD précédents.


```bash
source scripts/env.sh

az network vnet create -g $RG -n vnet-td06 -l $LOC --address-prefixes 10.60.0.0/16 \
  --subnet-name snet-mon --subnet-prefixes 10.60.1.0/24 --tags td=06

# VM de supervision (VM_SIZE_MEM : au moins 4 Go, car Prometheus et Grafana ont besoin de mémoire)
az vm create -g $RG -n vm-mon -l $LOC --image Ubuntu2404 --size $VM_SIZE_MEM \
  --vnet-name vnet-td06 --subnet snet-mon --nsg-rule NONE --public-ip-sku Standard \
  --admin-username azureuser --ssh-key-values $SSH_KEY.pub --custom-data td02/cloud-init.yaml --tags td=06

# VM supervisée
az vm create -g $RG -n vm-app -l $LOC --image Ubuntu2404 --size $VM_SIZE \
  --vnet-name vnet-td06 --subnet snet-mon --nsg-rule NONE --public-ip-sku Standard \
  --admin-username azureuser --ssh-key-values $SSH_KEY.pub --custom-data td06/cloud-init-app.yaml --tags td=06

az network nsg rule create -g $RG --nsg-name vm-monNSG -n admin-mon-ip --priority 100 \
  --access Allow --protocol Tcp --direction Inbound \
  --source-address-prefixes $MYIP/32 --destination-port-ranges 22 3000 9090
```

!!! info "Et le port 9100 de vm-app ?"
    Le NSG de `vm-app` n'a aucune règle entrante ajoutée : la règle par défaut *AllowVnetInBound* laisse `vm-mon` (même VNet) joindre le port 9100. Depuis Internet, rien n'est ouvert. `vm-app` a une IP publique uniquement pour télécharger Docker (sortie Internet).

## 2. Déployer Prometheus et Grafana (20 min)

```bash
MONIP=$(az vm show -g $RG -n vm-mon -d --query publicIps -o tsv)
APPIP=$(az vm show -g $RG -n vm-app -d --query privateIps -o tsv)

# Renseigner l'IP privée de vm-app dans la configuration
sed "s/CIBLE_VM2/$APPIP/" td06/prometheus.yml > /tmp/prometheus.yml

scp -i $SSH_KEY -r td06 azureuser@$MONIP:~/td06
scp -i $SSH_KEY /tmp/prometheus.yml azureuser@$MONIP:~/td06/prometheus.yml
ssh -i $SSH_KEY azureuser@$MONIP cloud-init status --wait   # Docker installé, groupe docker pris en compte à la connexion suivante
ssh -i $SSH_KEY azureuser@$MONIP
```

```bash
cd ~/td06
docker rm -f web 2>/dev/null           # le nginx du cloud-init du TD 2 n'est pas utile ici
export GRAFANA_PASSWORD='choisissez-un-mot-de-passe'
docker compose up -d
docker compose ps
curl -s localhost:9090/-/ready
exit
```

Ouvrez :

- **Prometheus** : `http://<MONIP>:9090` › *Status › Targets* : les trois cibles doivent être **UP**.
- **Grafana** : `http://<MONIP>:3000` (utilisateur `admin`, votre mot de passe). La source de données Prometheus est déjà configurée.

!!! question "Si une cible est DOWN"
    Lisez le message d'erreur dans *Targets*. Cause probable pour `vm-app` : cloud-init n'a pas fini (attendre), ou l'IP n'a pas été remplacée dans `prometheus.yml`.

??? success "Éléments de réponse"
    - **`context deadline exceeded` ou `connection refused` sur `vm-app`** : node_exporter n'est pas encore lancé. Vérifiez depuis le poste avec `az vm run-command invoke -g $RG -n vm-app --command-id RunShellScript --scripts "cloud-init status; docker ps"`.
    - **`no such host` ou une cible `CIBLE_VM2:9100`** : le `sed` n'a pas remplacé l'IP. Vérifiez `APPIP`, relancez le `sed` et le `scp`, puis faites `docker compose restart prometheus`.
    - **Le NSG n'est pas en cause** : la règle par défaut `AllowVnetInBound` autorise le 9100 entre les deux VM du même VNet.

## 3. PromQL (20 min)

Dans Prometheus, onglet **Query**, exécutez et expliquez :

```promql
up
node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes * 100
100 - (avg by (vm) (rate(node_cpu_seconds_total{mode="idle"}[2m])) * 100)
rate(node_network_receive_bytes_total{device="eth0"}[2m])
```

!!! question "Exercices"
    1. Pourquoi utilise-t-on `rate()` sur `node_cpu_seconds_total` mais pas sur `node_memory_MemAvailable_bytes` ?
    2. Écrivez la requête du **pourcentage d'espace disque utilisé** sur `/` pour chaque VM.
    3. Complétez la règle `DisquePlein` dans `alert.rules.yml` (seuil 85 %), puis rechargez Prometheus : `docker compose restart prometheus`.

??? success "Solution"
    1. **Compteur ou jauge.** `node_cpu_seconds_total` est un **compteur** : il ne fait qu'augmenter depuis le démarrage (secondes cumulées dans chaque mode). Sa valeur brute n'a pas de sens, seule sa **vitesse** en a un, d'où `rate()`. `node_memory_MemAvailable_bytes` est une **jauge** : elle monte et descend, et sa valeur est directement la mémoire disponible.
    2. **L'espace disque utilisé** :

        ```promql
        (1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}) * 100
        ```

    3. **La règle `DisquePlein`**, à ajouter dans `alert.rules.yml` avec le même retrait que les autres :

        ```yaml
              - alert: DisquePlein
                expr: (1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}) * 100 > 85
                for: 5m
                labels: { severity: warning }
                annotations:
                  summary: "Disque / rempli à {{ $value | printf \"%.0f\" }} % sur {{ $labels.vm }}"
        ```

        Vérifiez ensuite dans **Status › Rules** que la règle est chargée. Si Prometheus ne redémarre pas, lisez l'erreur avec `docker compose logs prometheus` : c'est presque toujours un retrait YAML.

## 4. Tableau de bord et alerte (25 min)

Dans Grafana :

1. **Dashboards › New › Import**, saisissez l'identifiant **1860** (*Node Exporter Full*), source de données *Prometheus*.
2. Créez votre propre tableau de bord avec trois panneaux : CPU, mémoire disponible, disque utilisé, par VM.

Provoquez l'alerte `CPUElevee` :

```bash
az vm run-command invoke -g $RG -n vm-app --command-id RunShellScript \
  --scripts "nohup stress-ng --cpu 0 --timeout 600s >/dev/null 2>&1 &"
```

Dans Prometheus, onglet **Alerts** : l'alerte passe de *inactive* à *pending* puis *firing*.

!!! question "Questions"
    1. Combien de temps entre le début de la charge et l'état *firing* ? À quoi correspond chaque étape (`rate[2m]`, `for: 2m`, intervalle d'évaluation) ?
    2. Ici l'alerte reste dans Prometheus. Quel composant faudrait-il ajouter pour recevoir un e-mail ou un message Teams ?
    3. Coupez node_exporter sur `vm-app` (`docker stop node-exporter` via run-command). Quelle alerte se déclenche ?

??? success "Solution"
    1. **Environ 2 à 4 minutes**, en additionnant :
        - **le scrape** (15 s) : Prometheus lit les compteurs toutes les 15 secondes ;
        - **`rate(…[2m])`** : la moyenne porte sur les 2 dernières minutes, donc la valeur dépasse 80 % au bout d'une à deux minutes de charge ;
        - **l'évaluation** (15 s) : la règle est testée toutes les 15 secondes. Dès que l'expression est vraie, l'alerte passe en ***pending*** ;
        - **`for: 2m`** : elle doit rester vraie 2 minutes de suite pour passer en ***firing***. Cela évite d'alerter sur un pic bref.
    2. **Alertmanager.** Prometheus évalue les règles et transmet les alertes à Alertmanager, qui les regroupe, les déduplique, les met en silence et les envoie : e-mail, Teams, Slack, PagerDuty… Il faut l'ajouter au `docker-compose.yml` et le déclarer dans la section `alerting` de `prometheus.yml`.
    3. **`CibleInjoignable`.** Prometheus n'arrive plus à lire `vm-app:9100`, donc `up` vaut 0 pour cette cible. L'alerte passe en *firing* après `for: 1m`. `CPUElevee` ne peut plus se déclencher pour `vm-app` : sans données, pas d'alerte, d'où l'importance d'une alerte sur `up`. Relancez ensuite l'exporter avec `docker start node-exporter`.

## 5. Azure Monitor (25 min)

### Métriques de plateforme

Au portail : **vm-app › Métriques**. Affichez *Percentage CPU* (moyenne) et *Network In Total*. Ces métriques viennent de l'**hôte** : aucun agent n'est nécessaire.

!!! question "Question"
    Comparez la courbe CPU d'Azure Monitor avec celle de Grafana pendant la charge. Pourquoi peuvent-elles différer légèrement ? Que voit node_exporter qu'Azure ne voit **pas** sans agent ? (Comparez la liste des métriques de la VM au portail avec celles de node_exporter : disque, mémoire, processus.)

??? success "Solution"
    - **Les courbes diffèrent un peu.** Azure Monitor mesure le CPU **depuis l'hôte**, en moyenne par minute. node_exporter le mesure **dans l'OS** (`/proc/stat`), et la requête lisse sur 2 minutes (`rate[2m]`). Les instants de mesure, les fenêtres et l'agrégation (moyenne, maximum) ne sont pas les mêmes. Les deux montrent pourtant la même tendance.
    - **Ce qu'Azure ne voit pas sans agent : l'intérieur de l'OS.** Il ne voit pas l'**espace disque** utilisé dans le système de fichiers, ni les **processus**, ni les **journaux**. Pour la mémoire, il ne donne au mieux qu'une métrique globale de mémoire disponible (*Available Memory Bytes*, selon les VM), sans le détail cache, buffers et applications. node_exporter, lui, lit tout cela dans l'OS.

### Une alerte de métrique

```bash
VMID=$(az vm show -g $RG -n vm-app --query id -o tsv)

az monitor action-group create -g $RG -n ag-td06 --short-name agtd06 \
  --action email moi <votre.adresse@exemple.fr> --tags td=06

az monitor metrics alert create -g $RG -n cpu-vm-app \
  --scopes $VMID --condition "avg Percentage CPU > 70" \
  --window-size 5m --evaluation-frequency 1m --severity 2 \
  --action ag-td06 --description "TD 6 : CPU élevé sur vm-app" --tags td=06
```

Relancez la charge et vérifiez la réception du courriel (quelques minutes).

### KQL avec Log Analytics (si disponible)

Cette partie demande les fournisseurs `Microsoft.OperationalInsights` et `Microsoft.Insights`.

1. Créez un espace de travail **dans votre groupe de ressources** :

    ```bash
    az monitor log-analytics workspace create -g $RG -n law-td06 -l $LOC --retention-time 30 --tags td=06
    ```

2. Au portail : **vm-app › Insights › Activer**, choisissez **Azure Monitor Agent** et l'espace `law-td06` (pas l'espace par défaut, qui serait créé dans un autre groupe : refusé).
3. Après 10 à 15 minutes, **law-td06 › Journaux**, exécutez :

```kql
// La VM envoie-t-elle des données ?
Heartbeat
| summarize dernier = max(TimeGenerated) by Computer

// CPU par tranches de 5 minutes
InsightsMetrics
| where Namespace == "Processor" and Name == "UtilizationPercentage"
| summarize CPU = avg(Val) by Computer, bin(TimeGenerated, 5m)
| render timechart

// Mémoire disponible (Mo)
InsightsMetrics
| where Namespace == "Memory" and Name == "AvailableMB"
| summarize MemoireMo = avg(Val) by Computer, bin(TimeGenerated, 5m)
```

!!! question "Synthèse"
    Complétez un tableau comparatif Azure Monitor / Prometheus + Grafana : mise en route, ce qui est collecté sans agent, langage de requête, alertes, coût, usage multicloud.

??? success "Éléments de réponse"
    | Critère | Azure Monitor | Prometheus + Grafana |
    |---|---|---|
    | Mise en route | Immédiate pour les métriques de plateforme ; agent et règle de collecte pour l'OS | Installer, configurer et héberger la pile (ici, une VM) |
    | Collecté sans agent | Métriques de l'hôte : CPU, réseau, disque (IOPS, débit) | Rien : il faut un exporter sur chaque cible |
    | Langage de requête | KQL (journaux), explorateur de métriques | PromQL |
    | Alertes | Règles de métriques et de journaux, groupes d'actions (e-mail, SMS, webhook, runbook) | Règles PromQL, envoi par Alertmanager |
    | Coût | Métriques de plateforme gratuites ; Log Analytics facturé au Go ingéré et à la rétention | Logiciels gratuits ; on paie l'hébergement, le stockage et l'exploitation |
    | Multicloud | Centré sur Azure (Azure Arc pour le reste) | Indépendant du fournisseur : même outil partout, sur site comme dans le cloud |

    En pratique, on combine souvent les deux : Azure Monitor pour la plateforme et le journal d'activité, Prometheus et Grafana pour les applications et le multicloud. Azure propose aussi des versions managées des deux (Azure Monitor managed service for Prometheus, Azure Managed Grafana).

## Nettoyage

```bash
bash scripts/nettoyage.sh
```

!!! warning "Espace Log Analytics"
    Un espace supprimé reste en suppression réversible 14 jours ; il n'est plus facturé. Les règles d'alerte et le groupe d'actions sont supprimés avec le reste.

## Ce qu'il faut retenir

- **Prometheus** tire les métriques des **exporters** ; **Grafana** les affiche ; les règles d'alerte s'écrivent en **PromQL**.
- **Azure Monitor** fournit sans agent les métriques de l'hôte ; il faut l'**agent** pour l'intérieur de l'OS (espace disque, détail de la mémoire, processus) et les journaux.
- Une bonne alerte a un **seuil**, une **durée** et un **destinataire**.
