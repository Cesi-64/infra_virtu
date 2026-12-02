# TD 2 · VM et conteneur Docker

**Durée** : 1 h 30 · **Coût** : 0,10 à 0,15 € · **Cours** : partie 2 (hyperviseurs, VM cloud, Docker)

## Objectifs

- Déployer une machine virtuelle Linux sécurisée.
- Installer Docker automatiquement avec **cloud-init**.
- Construire et exécuter une image Docker.
- Comprendre ce qu'est une VM dans le cloud : toutes les ressources qui la composent, ce qui est facturé.

```mermaid
flowchart LR
    P["Votre poste<br/>(adresse $MYIP)"]

    subgraph AZ["Azure · groupe $RG"]
        direction LR
        IP["IP publique<br/>statique"]
        NSG["NSG<br/>ports 22, 80, 8080<br/>source : $MYIP seulement"]

        subgraph VM["VM $VM_SIZE · Ubuntu 24.04"]
            direction TB
            D["Docker"]
            C1["conteneur web (nginx)<br/>port 80"]
            C2["conteneur monsite<br/>port 8080 → 80"]
            D --> C1
            D --> C2
        end
    end

    P --> IP --> NSG --> D
```

## 1. Créer la VM (15 min)

Regardez d'abord le fichier `td02/cloud-init.yaml` : il installe Docker et lance un conteneur nginx au premier démarrage.

```bash
source scripts/env.sh

az vm create -g $RG -n vm-td02 -l $LOC \
  --image Ubuntu2404 --size $VM_SIZE \
  --admin-username azureuser --ssh-key-values $SSH_KEY.pub \
  --custom-data td02/cloud-init.yaml \
  --public-ip-sku Standard \
  --nsg-rule NONE \
  --tags td=02
```

`--ssh-key-values $SSH_KEY.pub` dépose sur la VM la clé publique **dédiée aux TD**, créée par `env.sh`. On n'utilise pas `--generate-ssh-keys` : cette option réutilise `~/.ssh/id_rsa.pub` s'il existe, c'est-à-dire peut-être votre clé personnelle. Pour la même raison, chaque `ssh` précise la clé avec `-i $SSH_KEY`.

`--nsg-rule NONE` crée un NSG **sans** ouvrir le port 22 à tout Internet. On ouvre ensuite SSH et HTTP pour **votre adresse IP seulement** :

```bash
az network nsg rule create -g $RG --nsg-name vm-td02NSG -n ssh-http-mon-ip \
  --priority 100 --access Allow --protocol Tcp --direction Inbound \
  --source-address-prefixes $MYIP/32 --destination-port-ranges 22 80 8080
```

!!! warning "Depuis Cloud Shell"
    `$MYIP` n'est pas correct dans Cloud Shell. Ouvrez [api.ipify.org](https://api.ipify.org) dans votre navigateur et faites `export MYIP=<cette adresse>`.

!!! info "Comment cloud-init se lance-t-il ?"
    Rien de magique : il y a trois étapes.

    1. **Le CLI envoie le fichier.** `--custom-data` lit `td02/cloud-init.yaml` et l'encode en base64. Il le joint à la demande de création de la VM, dans le champ `customData` (64 Ko au maximum). Azure ne l'interprète pas : il le transmet.
    2. **Azure le remet à la VM.** Au premier démarrage, la VM reçoit un fichier de provisionnement. Il contient son nom, l'utilisateur, la clé SSH et le custom data.
    3. **L'image l'exécute.** L'image Ubuntu contient **cloud-init**, lancé par systemd à chaque démarrage. Au premier démarrage, il lit le custom data et l'applique par étapes. Il crée d'abord l'utilisateur et sa clé, installe ensuite les `packages`, puis exécute les `runcmd`.

    La ligne `#cloud-config` indique le format du fichier. S'il commençait par `#!/bin/bash`, il serait exécuté comme un simple script.

    À retenir :

    - **`az vm create` rend la main avant la fin de cloud-init.** Docker n'est peut-être pas encore installé. D'où le `cloud-init status --wait` du début de la section 2.
    - **cloud-init ne s'exécute qu'une fois par VM.** Un redémarrage ne relance pas `runcmd`. nginx revient seulement grâce à `--restart=always`.

    Sur la VM, vous pourrez vérifier :

    ```bash
    sudo cat /var/lib/cloud/instance/user-data.txt   # le fichier tel que la VM l'a reçu
    cloud-init analyze show                          # durée de chaque étape
    ```

## 2. Vérifier (15 min)

```bash
IP=$(az vm show -g $RG -n vm-td02 -d --query publicIps -o tsv); echo $IP
ssh -i $SSH_KEY azureuser@$IP cloud-init status --wait   # attend la fin de cloud-init, puis rend la main
ssh -i $SSH_KEY azureuser@$IP
```

!!! info "Pourquoi deux connexions ?"
    cloud-init ajoute `azureuser` au groupe `docker` (`usermod -aG docker`). Une session ouverte **avant** ne voit pas ce nouveau groupe, et `docker ps` y répond `permission denied`. La première commande attend la fin de cloud-init sans ouvrir de session. La seconde ouvre une session qui a le groupe. Si vous avez déjà ce message, faites `exit`, puis reconnectez-vous.

Sur la VM :

```bash
cloud-init status                      # status: done
tail -n 20 /var/log/cloud-init-output.log
docker ps
curl -s localhost | head -n 5
exit
```

Puis ouvrez `http://<IP>` dans votre navigateur : la page d'accueil de nginx s'affiche.

!!! tip "Si `docker` est introuvable alors que `cloud-init status` affiche `done`"
    cloud-init n'a pas pu lire le fichier et l'a ignoré sans échouer. Cherchez la raison :

    ```bash
    sudo grep -E 'WARNING|ERROR' /var/log/cloud-init.log
    ```

    `Failed loading yaml blob` signale un YAML invalide. Un accent dans le fichier suffit : `az vm create --custom-data` l'encode en latin-1, pas en UTF-8. Les fichiers cloud-init des TD sont donc écrits sans accents. Corrigez le fichier, puis supprimez et recréez la VM : cloud-init ne s'exécute qu'au premier démarrage.

!!! question "Questions"
    1. Combien de temps cloud-init a-t-il mis ? Où le voyez-vous ?
    2. Pourquoi l'utilisateur `azureuser` peut-il lancer `docker` sans `sudo` (après reconnexion) ?
    3. Que se passerait-il si la VM était dans un sous-réseau **privé** sans IP publique ni NAT Gateway ? (cours, partie 4)

??? success "Solution"
    1. **Durée de cloud-init.** La dernière ligne de `/var/log/cloud-init-output.log` indique la fin, avec le temps écoulé depuis le démarrage (`Up … seconds`). `cloud-init analyze show` détaille la durée de chaque étape. Comptez quelques minutes sur une petite VM. L'installation de Docker est l'étape la plus longue.
    2. **`docker` sans `sudo`.** La commande `usermod -aG docker azureuser` du `runcmd` ajoute `azureuser` au groupe `docker`. Ce groupe a le droit d'utiliser le socket `/var/run/docker.sock`. Les groupes d'un utilisateur sont lus **à l'ouverture de la session**. Si vous vous êtes connecté avant la fin de cloud-init, il faut donc vous reconnecter. Attention : être dans le groupe `docker` revient à être root sur la machine.
    3. **Sous-réseau privé.** Depuis le 31 mars 2026, un nouveau sous-réseau n'a plus d'accès sortant par défaut. Sans IP publique, sans NAT Gateway et sans règle de sortie de Load Balancer, la VM n'a donc pas Internet. `apt`, `get.docker.com` et le téléchargement de l'image nginx échouent. La VM démarre, mais sans Docker, et `cloud-init status` indique une erreur. Sans IP publique, vous ne pourriez pas non plus vous y connecter en SSH depuis votre poste : il faudrait Azure Bastion ou une VM de rebond. Le TD 3 traite ce cas avec une NAT Gateway.

## 3. Une image maison (20 min)

Copiez l'application sur la VM, construisez l'image et lancez-la sur le port 8080 :

```bash
scp -i $SSH_KEY -r td02/app azureuser@$IP:~/app
ssh -i $SSH_KEY azureuser@$IP
```

```bash
cd ~/app
docker build -t monsite:1.0 .
docker images
docker run -d -p 8080:80 --name monsite monsite:1.0
docker ps
exit
```

Ouvrez `http://<IP>:8080`.

!!! question "Questions"
    1. Combien de **couches** compte votre image (`docker history monsite:1.0`) ? D'où viennent-elles ?
    2. Modifiez `index.html`, reconstruisez avec le tag `1.1`. Pourquoi la construction est-elle si rapide ?
    3. Arrêtez et supprimez le conteneur `web` : `docker rm -f web`. Le redémarrage de la VM le fera-t-il revenir ? Et `monsite` ? (Indice : option `--restart`.)

??? success "Solution"
    1. **Les couches.** Presque toutes viennent de l'image de base `nginx:1.27-alpine` : le système Alpine, l'installation de nginx, sa configuration. Le nombre exact dépend de la version de l'image. Seules les lignes du haut de `docker history` viennent de votre `Dockerfile` :
        - `COPY index.html …` crée une vraie couche, de la taille du fichier ;
        - `EXPOSE 80` n'ajoute qu'une métadonnée (`0B`).
    2. **La reconstruction rapide.** Docker réutilise son **cache** couche par couche. L'image de base est déjà sur la VM : cloud-init l'a téléchargée pour le conteneur `web`. Seule l'étape `COPY` est refaite, car le contenu de `index.html` a changé. Rien n'est téléchargé.
    3. **Le redémarrage.**
        - `web` ne revient pas. `--restart=always` est une propriété **du conteneur**, et `docker rm` a supprimé le conteneur. cloud-init ne relance pas non plus son `runcmd`, puisqu'il ne s'exécute qu'une fois.
        - `monsite` existe toujours, mais il reste arrêté (`Exited`). Il a été lancé sans `--restart`, donc avec la valeur par défaut `no`. Relancez-le avec `docker start monsite`. Pour qu'il redémarre seul : `docker update --restart=unless-stopped monsite`.

## 4. Ce qui compose une VM (15 min)

```bash
az resource list -g $RG --query "[].{nom:name, type:type}" -o table
```

!!! question "Compte rendu"
    Pour chaque ressource listée, indiquez son rôle et si elle est **facturée**. Lesquelles le restent quand la VM est **désallouée** ?

??? success "Éléments de réponse"
    `az vm create` a créé six ressources. Leur nom est dérivé de celui de la VM.

    | Ressource | Rôle | Facturée ? | VM désallouée |
    |---|---|---|---|
    | `vm-td02` (machine virtuelle) | Calcul : vCPU et mémoire | Oui, à la seconde | **Non** |
    | `vm-td02_OsDisk_…` (disque managé) | Disque système | Oui, selon la taille **provisionnée** | **Oui** |
    | `vm-td02PublicIP` (IP publique Standard) | Adresse joignable depuis Internet | Oui, à l'heure | **Oui** |
    | `vm-td02VMNic` (carte réseau) | Relie la VM au sous-réseau | Non | — |
    | `vm-td02NSG` (groupe de sécurité réseau) | Pare-feu : vos règles 22, 80 et 8080 | Non | — |
    | `vm-td02VNET` (réseau virtuel) | Réseau privé et son sous-réseau | Non | — |

    Une VM désallouée continue donc de coûter : son disque et son IP publique. Seule la suppression arrête tous les frais, d'où le nettoyage en fin de TD.

Observez les métriques de plateforme (collectées sans agent) :

```bash
VMID=$(az vm show -g $RG -n vm-td02 --query id -o tsv)
az monitor metrics list --resource $VMID --metric "Percentage CPU" \
  --interval PT5M --aggregation Average -o table
```

Lancez une charge CPU de 3 minutes, puis relisez la métrique. La hausse apparaît avec quelques minutes de retard :

```bash
ssh -i $SSH_KEY azureuser@$IP "sudo apt-get install -y stress-ng >/dev/null && stress-ng --cpu 0 --timeout 180s"   # --cpu 0 : tous les vCPU
az monitor metrics list --resource $VMID --metric "Percentage CPU" \
  --interval PT1M --aggregation Average -o table
```

!!! info "Et la série B ?"
    Vous croiserez souvent des VM de **série B** (`B1s`, `B2s`…) dans les exemples et les cours. Ce sont des VM *burstables* : elles n'ont droit en continu qu'à une fraction de leur vCPU, leur **performance de base**. Quand elles consomment moins, elles accumulent des **crédits CPU**. Au-dessus, elles les dépensent. Crédits épuisés, la VM est bridée à sa performance de base. La métrique `CPU Credits Remaining` suit ce stock.

    Microsoft retire la série B v1 le **15 novembre 2028**, et les nouveaux abonnements ne peuvent plus en créer depuis juillet 2026. La série B v2 (`B2ats_v2`…) reste proposée. Selon votre compte, l'audit du TD 0 a pu choisir une taille v7 à **performance fixe** (`F1als_v7`…) ou une B v2. Regardez `echo $VM_SIZE` : si c'est une B v2, la métrique `CPU Credits Remaining` existe aussi pour votre VM.

## 5. Arrêter ou désallouer (10 min)

```bash
az vm stop -g $RG -n vm-td02          # arrêtée mais toujours allouée : calcul facturé
az vm get-instance-view -g $RG -n vm-td02 --query "instanceView.statuses[1].displayStatus" -o tsv

az vm deallocate -g $RG -n vm-td02    # désallouée : calcul non facturé
az vm get-instance-view -g $RG -n vm-td02 --query "instanceView.statuses[1].displayStatus" -o tsv

az vm start -g $RG -n vm-td02
az vm show -g $RG -n vm-td02 -d --query publicIps -o tsv
```

!!! question "Questions"
    1. Quelle est la différence de facturation entre `stop` et `deallocate` ?
    2. L'adresse IP publique a-t-elle changé après le redémarrage ? Pourquoi ? (Indice : SKU Standard, allocation statique.)
    3. Votre taille (`echo $VM_SIZE`) a-t-elle un **disque temporaire** ? Vérifiez avec `lsblk` sur la VM. (Indice : la lettre `d` dans le nom des tailles, par exemple `F1alds_v7`.)

??? success "Solution"
    1. **`stop` ou `deallocate`.**
        - `az vm stop` éteint le système, mais la VM garde sa place sur le serveur physique. Le calcul reste **facturé**, et le CLI vous en avertit.
        - `az vm deallocate` libère ce serveur. Le calcul n'est plus facturé, mais le disque et l'IP publique le restent (section 4).
    2. **L'IP publique.** Elle n'a pas changé. Une IP publique de SKU **Standard** a toujours une allocation **statique** : l'adresse vous est réservée jusqu'à la suppression de la ressource, même VM désallouée. C'est aussi pour cela qu'elle est facturée en permanence. Les anciennes IP Basic dynamiques changeaient d'adresse, mais Microsoft les a retirées le 30 septembre 2025.
    3. **Le disque temporaire.** Dans le nom d'une taille, la lettre **`d`** signale un disque temporaire local (`F1alds_v7`, `D2ads_v5`). Les tailles choisies par l'audit n'en ont pas : `lsblk` ne montre que le disque système. Sur une taille avec `d`, ce disque est attaché au serveur physique : après une désallocation, la VM redémarre souvent sur un autre serveur, avec un disque temporaire vide. N'y mettez que des données jetables : cache, fichiers de travail, swap.

## Bonus · La même VM en Terraform

Le dossier `terraform/td02` décrit la même VM (VNet, sous-réseau, NSG limité à votre IP, IP publique, carte réseau, VM, cloud-init).

```bash
cd terraform/td02
terraform init
terraform apply \
  -var subscription_id=$(az account show --query id -o tsv) \
  -var resource_group=$RG -var my_ip=$MYIP -var vm_size=$VM_SIZE \
  -var ssh_public_key_path=$SSH_KEY.pub
terraform output url
terraform destroy -var subscription_id=$(az account show --query id -o tsv) \
  -var resource_group=$RG -var my_ip=$MYIP -var vm_size=$VM_SIZE \
  -var ssh_public_key_path=$SSH_KEY.pub
cd ../..
```

!!! info "Pourquoi `resource_provider_registrations = \"none\"` ?"
    Par défaut, le provider Azure de Terraform enregistre de nombreux fournisseurs de ressources dans l'abonnement, ce qui ralentit le premier `apply`. Vous avez déjà enregistré ceux des TD au TD 0 : on désactive cette étape.

## Nettoyage

```bash
bash scripts/nettoyage.sh
```

## Ce qu'il faut retenir

- Une VM cloud, c'est une VM, un disque, une carte réseau, une IP publique, un NSG, un VNet : **tout** se nettoie.
- **cloud-init** rend un serveur reproductible.
- **Désallouer** arrête la facturation du calcul, pas celle du disque ni de l'IP.
