# TD 3 · Rendre une application élastique

**Durée** : 2 h · **Coût** : 0,35 à 0,50 € · **Cours** : partie 3 (auto-scaling, répartiteur, Spot, serverless)

## Objectifs

- Déployer un **VM Scale Set** derrière un **Load Balancer**.
- Configurer l'**auto-scaling** et l'observer sous charge.
- Comprendre les limites des instances **Spot**.
- Comparer avec un service **serverless** qui descend à zéro.

```mermaid
graph LR
    U[Votre navigateur] -->|HTTP 80| LB[Load Balancer Standard<br/>sonde HTTP]
    LB --> I1[Instance 1]
    LB --> I2[Instance 2]
    LB -.-> I3[Instance 3<br/>ajoutée par l'autoscale]
    I1 & I2 & I3 -->|apt, mises à jour| NAT[NAT Gateway] --> Internet
```

!!! info "Pourquoi une NAT Gateway ?"
    Depuis le 31 mars 2026, les nouveaux sous-réseaux Azure sont **privés par défaut** : une instance sans IP publique ne sort plus sur Internet. Or cloud-init doit télécharger nginx. On donne donc au sous-réseau une sortie **explicite** : la NAT Gateway (coût de l'ordre de 0,05 € par heure, IP comprise).

!!! warning "Quota de vCPU"
    Le quota de vCPU de l'offre Azure for Students est faible (`bash scripts/audit.sh`, section 6). Le scale set est limité à 3 instances de taille `$VM_SIZE` (`--max-count 3`) : ne montez pas plus haut, et supprimez les VM des TD précédents avant de commencer. En cas de `QuotaExceeded`, voir l'annexe Dépannage.

## 1. Le réseau (15 min)

```bash
source scripts/env.sh

# VNet et sous-réseau
az network vnet create -g $RG -n vnet-td03 -l $LOC \
  --address-prefixes 10.30.0.0/16 --subnet-name snet-web --subnet-prefixes 10.30.1.0/24 --tags td=03

# NSG du sous-réseau : HTTP depuis votre IP (la sonde du Load Balancer est autorisée par une règle par défaut)
az network nsg create -g $RG -n nsg-td03 -l $LOC --tags td=03
az network nsg rule create -g $RG --nsg-name nsg-td03 -n http-mon-ip --priority 100 \
  --access Allow --protocol Tcp --direction Inbound \
  --source-address-prefixes $MYIP/32 --destination-port-ranges 80

# Sortie Internet explicite
az network public-ip create -g $RG -n pip-nat-td03 -l $LOC --sku Standard --tags td=03
az network nat gateway create -g $RG -n nat-td03 -l $LOC --public-ip-addresses pip-nat-td03 --tags td=03

az network vnet subnet update -g $RG --vnet-name vnet-td03 -n snet-web \
  --network-security-group nsg-td03 --nat-gateway nat-td03
```

## 2. Le VM Scale Set et son Load Balancer (20 min)

```bash
az vmss create -g $RG -n vmss-td03 -l $LOC \
  --orchestration-mode Uniform \
  --image Ubuntu2404 --vm-sku $VM_SIZE --instance-count 2 \
  --vnet-name vnet-td03 --subnet snet-web \
  --lb lb-td03 --backend-pool-name bepool-td03 --public-ip-address pip-lb-td03 \
  --upgrade-policy-mode Automatic \
  --admin-username azureuser --ssh-key-values $SSH_KEY.pub \
  --custom-data td03/cloud-init-web.yaml \
  --tags td=03
```

Le Load Balancer est créé, mais il ne sait pas encore quoi répartir. On ajoute une **sonde de santé** et une **règle** HTTP :

```bash
FE=$(az network lb frontend-ip list -g $RG --lb-name lb-td03 --query "[0].name" -o tsv)

az network lb probe create -g $RG --lb-name lb-td03 -n sonde-http \
  --protocol Http --port 80 --path /

az network lb rule create -g $RG --lb-name lb-td03 -n regle-http \
  --protocol Tcp --frontend-port 80 --backend-port 80 \
  --frontend-ip-name $FE --backend-pool-name bepool-td03 \
  --probe-name sonde-http --disable-outbound-snat true
```

Testez (attendez 2 à 3 minutes que cloud-init installe nginx) :

```bash
LBIP=$(az network public-ip show -g $RG -n pip-lb-td03 --query ipAddress -o tsv)
for i in $(seq 1 10); do curl -s http://$LBIP | grep -o "Instance [^<]*"; done
```

!!! question "Questions"
    1. Les réponses alternent-elles entre les instances ? Pourquoi pas parfaitement ? (Indice : répartition par hachage de la connexion.)
    2. Pourquoi les instances n'ont-elles **pas** d'IP publique ? Comment sortent-elles sur Internet ?
    3. Arrêtez nginx sur une instance (`az vmss run-command invoke -g $RG -n vmss-td03 --instance-id 0 --command-id RunShellScript --scripts "systemctl stop nginx"`). Que fait le Load Balancer au bout de quelques secondes ? Relancez nginx ensuite.

??? success "Solution"
    1. **Une alternance imparfaite.** Le Load Balancer n'alterne pas à tour de rôle. Il choisit l'instance par un **hachage** de la connexion : IP et port source, IP et port de destination, protocole. Chaque `curl` ouvre une nouvelle connexion avec un nouveau port source, donc le résultat du hachage change à chaque fois. Sur 10 requêtes, la répartition est donc irrégulière. Un navigateur, lui, garde sa connexion ouverte et reste souvent sur la même instance.
    2. **Pas d'IP publique.** Les instances ne sont joignables que par l'IP du Load Balancer : la surface d'attaque est plus petite, et on n'a qu'une seule adresse à protéger. Pour sortir sur Internet (apt, cloud-init), elles passent par la **NAT Gateway** du sous-réseau. L'option `--disable-outbound-snat true` de la règle empêche le Load Balancer de servir lui-même de sortie.
    3. **nginx arrêté.** La sonde `sonde-http` n'obtient plus de réponse sur le port 80. Après quelques échecs consécutifs, l'instance est retirée de la répartition et toutes les réponses viennent de l'autre instance. La VM, elle, reste « en cours d'exécution » : le Load Balancer ne la répare pas, il l'écarte. Quand nginx redémarre, la sonde réussit de nouveau et l'instance reçoit à nouveau du trafic.

## 3. L'auto-scaling (15 min)

```bash
az monitor autoscale create -g $RG -n autoscale-td03 \
  --resource vmss-td03 --resource-type Microsoft.Compute/virtualMachineScaleSets \
  --min-count 1 --max-count 3 --count 2 --tags td=03

az monitor autoscale rule create -g $RG --autoscale-name autoscale-td03 \
  --condition "Percentage CPU > 60 avg 5m" --scale out 1

az monitor autoscale rule create -g $RG --autoscale-name autoscale-td03 \
  --condition "Percentage CPU < 25 avg 5m" --scale in 1

az monitor autoscale show -g $RG -n autoscale-td03 --query "profiles[0].rules[].{metrique:metricTrigger.metricName, operateur:metricTrigger.operator, seuil:metricTrigger.threshold, action:scaleAction.direction}" -o table
```

!!! warning "Si la commande échoue avec `MissingSubscriptionRegistration`"
    Le fournisseur `Microsoft.Insights` n'est pas enregistré dans l'abonnement. Enregistrez-le (`az provider register -n Microsoft.Insights`), attendez quelques minutes que `az provider show -n Microsoft.Insights --query registrationState` donne `Registered`, puis relancez la commande.

!!! question "Avant de lancer la charge"
    Le maximum est fixé à 3 instances. Pourquoi est-ce important ici ? (Pensez au coût et au **quota de vCPU** vu au TD 0.)

??? success "Solution"
    - **Le coût.** Sans plafond, une charge anormale (bug, boucle, attaque) ajouterait des VM sans limite, et la facture suivrait.
    - **Le quota de vCPU.** Trois instances représentent 3 fois les vCPU de `$VM_SIZE` (3 vCPU pour une `F1als_v7`, 6 pour une taille à 2 vCPU). Vérifiez avec la section 6 de l'audit que cela tient dans le quota de votre région. Au-delà, l'autoscale demanderait des VM que le quota refuse : l'échec apparaîtrait seulement dans l'historique de mise à l'échelle.

## 4. Mettre sous charge et observer (25 min)

Lancez une charge CPU de 15 minutes sur chaque instance :

```bash
for ID in $(az vmss list-instances -g $RG -n vmss-td03 --query "[].instanceId" -o tsv); do
  az vmss run-command invoke -g $RG -n vmss-td03 --instance-id $ID --command-id RunShellScript \
    --scripts "nohup stress-ng --cpu 0 --timeout 900s >/dev/null 2>&1 &" -o none
done
```

Observez, toutes les 2 minutes :

```bash
az vmss list-instances -g $RG -n vmss-td03 --query "[].{id:instanceId, etat:provisioningState}" -o table
az monitor activity-log list -g $RG --offset 30m \
  --query "[?contains(operationName.value,'autoscale')].{heure:eventTimestamp, op:operationName.localizedValue, statut:status.value}" -o table
```

Au portail : **VM Scale Set › Mise à l'échelle › Historique de l'exécution**, et **Métriques** (Percentage CPU, moyenne, par instance).

!!! question "Compte rendu"
    1. Au bout de combien de minutes la troisième instance est-elle apparue ? Expliquez ce délai (fenêtre de 5 minutes, création de la VM, cloud-init).
    2. La nouvelle instance reçoit-elle du trafic tout de suite ? Qu'est-ce qui le décide ?
    3. Après la fin de la charge, combien de temps avant le retour à 2, puis à 1 instance ?
    4. Votre taille (`echo $VM_SIZE`) est-elle à performance **fixe** (v7) ou à **crédit CPU** (série B, voir l'encadré du TD 2) ? Pourquoi un test de charge sur une VM à crédit CPU peut-il être trompeur ?

??? success "Éléments de réponse"
    1. **Le délai d'apparition.** Comptez en général **7 à 12 minutes**, qui s'additionnent ainsi :
        - la règle porte sur une **moyenne sur 5 minutes** : il faut 5 minutes de CPU élevé avant qu'elle se déclenche ;
        - les métriques arrivent avec un peu de retard, et l'autoscale ne les évalue qu'à intervalles réguliers ;
        - la création de la VM prend une à deux minutes ;
        - cloud-init installe ensuite nginx et stress-ng.
    2. **Le trafic vers la nouvelle instance.** Elle entre dans le pool du Load Balancer dès sa création, mais elle ne reçoit du trafic que lorsque la **sonde de santé** réussit, c'est-à-dire quand cloud-init a démarré nginx. Elle ne reçoit pas non plus la charge `stress-ng`, lancée seulement sur les instances existantes.
    3. **Le retour à 1 instance.** La charge dure 900 s (15 min). Il faut ensuite 5 minutes de CPU sous 25 % pour retirer une instance. Puis la pause par défaut de 5 minutes (*cooldown*) s'applique avant l'action suivante. Comptez donc environ 5 à 10 minutes pour revenir à 2 instances, puis environ 5 minutes de plus pour revenir à 1, le minimum.
    4. **Le crédit CPU.** Une VM de série B qui a épuisé ses crédits est bridée à sa **performance de base**, une fraction de son vCPU. `Percentage CPU` retombe alors vers cette valeur, alors que l'application est saturée. L'autoscale voit un CPU bas et peut même **retirer** une instance au pire moment. Le résultat dépend en plus du stock de crédits au départ du test. Le test mesure le bridage, pas le besoin réel. Avec une taille à performance fixe, 100 % de CPU signifie vraiment 100 % de la capacité achetée.

## 5. Une instance Spot (15 min)

Une VM **Spot** utilise la capacité **inutilisée** d'Azure, à prix réduit. En échange, Azure peut la reprendre à tout moment : c'est l'**éviction**. Créez-en une petite, sans IP publique ni port ouvert, car vous ne vous y connecterez pas :

```bash
az vm create -g $RG -n vm-spot -l $LOC \
  --image Ubuntu2404 --size $VM_SIZE \
  --priority Spot --eviction-policy Deallocate --max-price -1 \
  --public-ip-address "" --nsg-rule NONE \
  --admin-username azureuser --ssh-key-values $SSH_KEY.pub \
  --tags td=03
```

`--max-price -1` signifie que vous acceptez de payer jusqu'au prix normal. La VM ne sera donc évincée que si Azure a besoin de la capacité, jamais pour une question de prix.

Vérifiez sa configuration, puis simulez une éviction :

```bash
az vm show -g $RG -n vm-spot \
  --query "{priorite:priority, eviction:evictionPolicy, prixMax:billingProfile.maxPrice}" -o table

az vm simulate-eviction -g $RG -n vm-spot

# À relancer toutes les 30 secondes, jusqu'au changement d'état
az vm get-instance-view -g $RG -n vm-spot --query "instanceView.statuses[1].displayStatus" -o tsv
```

!!! question "Questions"
    1. Dans quel état se trouve la VM après l'éviction ? Combien de temps cela a-t-il pris ?
    2. Avec `--eviction-policy Deallocate`, que reste-t-il de facturé ? Et avec `Delete` ?
    3. Comment une application qui tourne sur la VM peut-elle savoir qu'elle va être évincée ? (cours, partie 3)

??? success "Solution"
    1. **L'état.** La VM passe à `VM deallocated`. Notez le délai observé dans votre compte rendu. Vous pouvez la redémarrer avec `az vm start`, si Azure a de nouveau de la capacité Spot.
    2. **La facturation.**
        - Avec `Deallocate`, le calcul n'est plus facturé, mais le **disque** reste facturé, comme pour une VM désallouée au TD 2.
        - Avec `Delete`, la VM et ses disques sont supprimés. Plus rien n'est facturé, mais les données sont perdues.
    3. **Le préavis.** Azure publie un événement `Preempt` dans les **Scheduled Events**, que la VM lit sur le service de métadonnées (`169.254.169.254`). Le préavis est d'environ **30 secondes** : juste le temps de sauvegarder son état ou de terminer proprement.

Comparez ensuite les prix grâce à l'**API publique de tarification** (sans authentification) :

```bash
curl -s "https://prices.azure.com/api/retail/prices?\$filter=armRegionName%20eq%20'$LOC'%20and%20armSkuName%20eq%20'$VM_SIZE'%20and%20priceType%20eq%20'Consumption'" \
  | python3 -c "
import sys, json
for i in json.load(sys.stdin)['Items']:
    if 'Windows' not in i['productName']:
        print(f\"{i['skuName']:<28} {i['retailPrice']:.4f} {i['currencyCode']}/h\")"
```

!!! question "Question"
    Quel est le pourcentage de remise de la version **Spot** ? Pour quelles charges de travail de votre entreprise serait-ce pertinent ?

??? success "Éléments de réponse"
    - **Le calcul.** Remise = 1 − (prix de la ligne `… Spot` / prix de la ligne normale). En décembre 2026, elle était d'environ **80 %** pour `F1als_v7` en `francecentral`. Microsoft annonce **jusqu'à 90 %**. Le prix Spot varie selon la région et la capacité disponible : comparez les lignes obtenues, pas un chiffre du cours. Ignorez une éventuelle ligne `Low Priority`, qui concerne Azure Batch.
    - **Les charges pertinentes.** Celles qui supportent une interruption avec 30 secondes de préavis : calculs par lots, agents de build CI, rendus, tests, environnements de développement, entraînement de modèles avec points de reprise.
    - **Les charges à éviter.** Les bases de données, les services avec état, et tout ce qui doit rester disponible en continu sans autre instance pour prendre le relais.

!!! note "Si Spot est refusé"
    Sur certaines offres (Azure for Students, offres sponsorisées), Spot est refusé, ou limité par le quota *Total Regional Low-priority vCPUs* (section 6 de l'audit). Notez simplement le message obtenu. La comparaison de prix par l'API fonctionne dans tous les cas. La série B v1 est **exclue** de Spot, mais les tailles choisies par l'audit (v7 ou B v2) sont compatibles.

## 6. Serverless : un conteneur qui descend à zéro (20 min)

Cette partie utilise **Azure Container Apps** (fournisseur `Microsoft.App`, enregistré au TD 0). Si la création échoue avec `MissingSubscriptionRegistration`, vérifiez l'enregistrement : `az provider show -n Microsoft.App --query registrationState`.

```bash
az extension add --name containerapp --upgrade --only-show-errors

az containerapp env create -g $RG -n cae-td03 -l $LOC --logs-destination none --tags td=03

az containerapp create -g $RG -n ca-td03 --environment cae-td03 \
  --image mcr.microsoft.com/k8se/quickstart:latest \
  --ingress external --target-port 80 \
  --min-replicas 0 --max-replicas 5 \
  --scale-rule-name http --scale-rule-type http --scale-rule-http-concurrency 5 --tags td=03

URL=https://$(az containerapp show -g $RG -n ca-td03 --query properties.configuration.ingress.fqdn -o tsv)
echo $URL
```

1. Appelez l'URL une première fois et mesurez le temps : `curl -s -o /dev/null -w "%{time_total}s\n" $URL`. Recommencez : la différence est le **démarrage à froid**.
2. Envoyez une rafale de requêtes et observez le nombre de répliques :

    ```bash
    for i in $(seq 1 300); do curl -s -o /dev/null $URL & done; wait
    az containerapp replica list -g $RG -n ca-td03 --query "length(@)"
    ```

3. Attendez 5 à 10 minutes sans trafic et recomptez les répliques.

!!! question "Comparaison"
    Remplissez le tableau : VM Scale Set et Container Apps, pour le délai d'ajout de capacité, le minimum d'instances, ce que vous payez sans trafic, ce que vous devez gérer.

??? success "Éléments de réponse"
    | Critère | VM Scale Set | Container Apps |
    |---|---|---|
    | Délai d'ajout de capacité | **Minutes** : fenêtre de 5 min, création de la VM, cloud-init | **Secondes** : une nouvelle réplique du conteneur ; un démarrage à froid depuis zéro |
    | Minimum d'instances | 1 dans ce TD (`--min-count 1`) | **0** (`--min-replicas 0`) |
    | Ce que vous payez sans trafic | Les VM restantes, leurs disques, l'IP du Load Balancer, la NAT Gateway | Rien pour les répliques : à zéro, plus de calcul facturé |
    | Ce que vous devez gérer | Le système (mises à jour, image), cloud-init, le Load Balancer, la sonde, les règles d'autoscale, le NSG, la sortie Internet | L'image du conteneur et la règle de mise à l'échelle : la plateforme gère le reste |

    Le prix du serverless : le démarrage à froid, moins de contrôle sur l'environnement, et un modèle de facturation qui devient cher sous une charge forte et constante.

## Nettoyage

```bash
bash scripts/nettoyage.sh
```

!!! warning "Vérifiez"
    La NAT Gateway et les IP publiques sont facturées à l'heure, même sans trafic. Le groupe doit être **vide**.

## Ce qu'il faut retenir

- Élasticité = instances **identiques et sans état** + **répartiteur** avec **sonde** + **règles** de scale out **et** de scale in.
- L'autoscale réagit en **minutes** ; le serverless en **secondes**, jusqu'à **zéro**.
- Spot : jusqu'à 90 % moins cher, mais Azure peut reprendre la VM avec 30 secondes de préavis. Pas pour toutes les tailles : la série B v1 en est exclue.
