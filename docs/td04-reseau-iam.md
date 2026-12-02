# TD 4 · Réseau et accès sécurisés

**Durée** : 2 h · **Coût** : 0,25 à 0,40 € · **Cours** : parties 4 et 5 (VNet, NSG, peering, IAM, RBAC, Policy)

## Objectifs

- Construire un VNet segmenté en sous-réseaux, filtré par des **NSG** et des **ASG**.
- Relier deux réseaux par **peering** et constater la non-transitivité.
- Distinguer **authentification**, **autorisation RBAC** et **policy** en provoquant chaque type de refus.

```mermaid
graph LR
    P[Votre poste] -->|SSH depuis votre IP| W
    subgraph vnet-a [VNet A · 10.40.0.0/16]
      subgraph web [snet-web · NSG]
        W[vm-web<br/>ASG web]
      end
      subgraph data [snet-data · NSG]
        D[vm-data<br/>ASG data<br/>pas d'IP publique]
      end
    end
    W -->|8080 autorisé| D
    W -.->|22 refusé| D
    subgraph vnet-b [VNet B · 10.41.0.0/16]
      B[vm-b]
    end
    vnet-a <-->|peering| vnet-b
```

## 1. Le réseau segmenté (20 min)

```bash
source scripts/env.sh

az network vnet create -g $RG -n vnet-a -l $LOC --address-prefixes 10.40.0.0/16 \
  --subnet-name snet-web --subnet-prefixes 10.40.1.0/24 --tags td=04
az network vnet subnet create -g $RG --vnet-name vnet-a -n snet-data --address-prefixes 10.40.2.0/24

# Groupes de sécurité d'application : des rôles plutôt que des adresses IP
az network asg create -g $RG -n asg-web -l $LOC --tags td=04
az network asg create -g $RG -n asg-data -l $LOC --tags td=04

# Un NSG par sous-réseau
az network nsg create -g $RG -n nsg-web -l $LOC --tags td=04
az network nsg create -g $RG -n nsg-data -l $LOC --tags td=04
az network nsg rule create -g $RG --nsg-name nsg-web -n ssh-mon-ip --priority 100 \
  --access Allow --protocol Tcp --direction Inbound \
  --source-address-prefixes $MYIP/32 --destination-port-ranges 22

az network vnet subnet update -g $RG --vnet-name vnet-a -n snet-web --network-security-group nsg-web
az network vnet subnet update -g $RG --vnet-name vnet-a -n snet-data --network-security-group nsg-data
```

Deux VM : `vm-web` avec IP publique, `vm-data` **sans** IP publique.

!!! warning "Quota de vCPU"
    Ce TD utilise jusqu'à **trois** VM `$VM_SIZE` en même temps (`vm-web`, `vm-data`, puis `vm-b`). Avec une taille à 2 vCPU, cela fait 6 vCPU. Vérifiez votre quota (`bash scripts/audit.sh`, section 6) et supprimez les VM restantes des TD précédents. Si `vm-b` est refusée pour quota (`QuotaExceeded`), supprimez `vm-data`, qui ne sert plus après la section 2 : `az vm delete -g $RG -n vm-data --yes`.

```bash
az vm create -g $RG -n vm-web -l $LOC --image Ubuntu2404 --size $VM_SIZE \
  --vnet-name vnet-a --subnet snet-web --asgs asg-web --nsg "" \
  --public-ip-sku Standard --admin-username azureuser --ssh-key-values $SSH_KEY.pub --tags td=04

az vm create -g $RG -n vm-data -l $LOC --image Ubuntu2404 --size $VM_SIZE \
  --vnet-name vnet-a --subnet snet-data --asgs asg-data --nsg "" \
  --public-ip-address "" --admin-username azureuser --ssh-key-values $SSH_KEY.pub --tags td=04
```

`--nsg ""` : pas de NSG sur la carte réseau, ce sont ceux des sous-réseaux qui filtrent.

Sur `vm-data`, lancez un petit serveur web sur le port 8080 (sans SSH : par la commande à distance d'Azure) :

```bash
az vm run-command invoke -g $RG -n vm-data --command-id RunShellScript \
  --scripts "nohup python3 -m http.server 8080 --directory /etc >/dev/null 2>&1 &"
DATAIP=$(az vm show -g $RG -n vm-data -d --query privateIps -o tsv); echo $DATAIP
WEBIP=$(az vm show -g $RG -n vm-web -d --query publicIps -o tsv); echo $WEBIP
```

## 2. Filtrer entre sous-réseaux (25 min)

Depuis `vm-web`, testez l'accès à `vm-data` :

```bash
ssh -i $SSH_KEY azureuser@$WEBIP "curl -s -m 5 -o /dev/null -w 'HTTP 8080 : %{http_code}\n' http://$DATAIP:8080/ ; nc -zv -w 3 $DATAIP 22"
```

!!! question "Question"
    Les deux accès fonctionnent alors que `nsg-data` n'a **aucune** règle. Pourquoi ? (Affichez les règles par défaut : `az network nsg rule list -g $RG --nsg-name nsg-data --include-default -o table`.)

??? success "Solution"
    Un NSG sans règle n'est pas vide : il contient trois **règles par défaut** en entrée, de priorité 65000 à 65500.

    | Priorité | Nom | Effet |
    |---|---|---|
    | 65000 | `AllowVnetInBound` | Autorise **tout** le trafic venant du VNet (et des réseaux appairés) |
    | 65001 | `AllowAzureLoadBalancerInBound` | Autorise les sondes du Load Balancer |
    | 65500 | `DenyAllInBound` | Refuse tout le reste, dont Internet |

    `vm-web` est dans le même VNet : `AllowVnetInBound` laisse passer le 8080 **et** le 22. Les règles par défaut ne se suppriment pas, mais on peut les **précéder** par une règle de priorité plus forte (nombre plus petit).

Appliquez le moindre privilège : seul le rôle **web** peut joindre le rôle **data**, et seulement sur 8080 ; tout autre trafic interne est refusé.

```bash
az network nsg rule create -g $RG --nsg-name nsg-data -n web-vers-data-8080 --priority 100 \
  --access Allow --protocol Tcp --direction Inbound \
  --source-asgs asg-web --destination-asgs asg-data --destination-port-ranges 8080

az network nsg rule create -g $RG --nsg-name nsg-data -n refus-vnet --priority 4000 \
  --access Deny --protocol '*' --direction Inbound \
  --source-address-prefixes VirtualNetwork --destination-address-prefixes '*' --destination-port-ranges '*'
```

Retestez la même commande SSH.

!!! question "Questions"
    1. Quel accès passe encore, lequel est bloqué ?
    2. Pourquoi une règle de priorité 4000 et pas 100 ?
    3. Quel est l'intérêt des ASG par rapport à une règle écrite avec `10.40.1.0/24` ?
    4. Utilisez **Network Watcher › Vérification du flux IP** au portail (ou `az network watcher test-ip-flow`) pour confirmer quelle règle décide.

??? success "Solution"
    1. **Le 8080 passe, le 22 est bloqué.** Le 8080 correspond à la règle 100 (`web-vers-data-8080`). Le 22 n'y correspond pas : il descend jusqu'à `refus-vnet` (4000), qui refuse avant `AllowVnetInBound` (65000). `nc` affiche un délai dépassé.
    2. **La priorité 4000.** Les règles sont évaluées de la plus petite priorité à la plus grande, et la première qui correspond décide. Avec un refus à 100, il faudrait placer chaque autorisation avant. Avec un refus à 4000, on garde toute la plage 100 à 3999 pour de futures autorisations, et le refus reste le dernier filet avant les règles par défaut.
    3. **L'intérêt des ASG.** La règle exprime un **rôle** (« web vers data ») et non une adresse. Une nouvelle VM web placée dans `asg-web` est couverte sans modifier la règle, même dans un autre sous-réseau. Une VM d'un autre rôle placée par erreur dans `snet-web`, elle, n'obtient pas l'accès.
    4. **Vérification du flux IP.** Par exemple : `az network watcher test-ip-flow -g $RG --vm vm-data --direction Inbound --protocol TCP --local $DATAIP:22 --remote <IP privée de vm-web>:50000`. Le résultat est `Deny` avec la règle `refus-vnet`, et `Allow` avec `web-vers-data-8080` pour le port 8080.

## 3. Peering et non-transitivité (25 min)

```bash
az network vnet create -g $RG -n vnet-b -l $LOC --address-prefixes 10.41.0.0/16 \
  --subnet-name snet-b --subnet-prefixes 10.41.1.0/24 --tags td=04
az vm create -g $RG -n vm-b -l $LOC --image Ubuntu2404 --size $VM_SIZE \
  --vnet-name vnet-b --subnet snet-b --public-ip-address "" --nsg "" \
  --admin-username azureuser --ssh-key-values $SSH_KEY.pub --tags td=04
BIP=$(az vm show -g $RG -n vm-b -d --query privateIps -o tsv)

ssh -i $SSH_KEY azureuser@$WEBIP "ping -c 2 -W 2 $BIP"      # échec : réseaux isolés
```

Créez le peering dans **les deux sens** :

```bash
az network vnet peering create -g $RG -n a-vers-b --vnet-name vnet-a --remote-vnet vnet-b --allow-vnet-access
az network vnet peering create -g $RG -n b-vers-a --vnet-name vnet-b --remote-vnet vnet-a --allow-vnet-access
az network vnet peering list -g $RG --vnet-name vnet-a --query "[].{nom:name, etat:peeringState}" -o table

ssh -i $SSH_KEY azureuser@$WEBIP "ping -c 2 -W 2 $BIP"      # succès
```

Ajoutez un troisième réseau `vnet-c`, relié **seulement** à `vnet-b` :

```bash
az network vnet create -g $RG -n vnet-c -l $LOC --address-prefixes 10.42.0.0/16 \
  --subnet-name snet-c --subnet-prefixes 10.42.1.0/24 --tags td=04
az network vnet peering create -g $RG -n b-vers-c --vnet-name vnet-b --remote-vnet vnet-c --allow-vnet-access
az network vnet peering create -g $RG -n c-vers-b --vnet-name vnet-c --remote-vnet vnet-b --allow-vnet-access

# Les routes réellement appliquées à la carte réseau de vm-web
az network nic show-effective-route-table -g $RG -n vm-webVMNic -o table
```

!!! question "Questions"
    1. La table de routes de `vm-web` contient-elle `10.42.0.0/16` ? Que pouvez-vous en conclure ?
    2. Que faudrait-il pour que A joigne C ? Citez deux solutions (cours : hub & spoke).
    3. Pourquoi n'aurait-on pas pu créer un peering entre `10.40.0.0/16` et un réseau `10.40.128.0/17` ?

??? success "Solution"
    1. **Non.** La table contient `10.41.0.0/16` (type `VNetPeering`) mais pas `10.42.0.0/16`. A ne connaît que les réseaux auxquels il est **directement** appairé. Le peering n'est pas transitif : B ne relaie pas le trafic de A vers C.
    2. **Pour que A joigne C** :
        - un **peering direct** A ↔ C (simple, mais le nombre de peerings grandit vite : maillage complet) ;
        - un modèle **hub & spoke** : B devient le hub et héberge un **routeur** (Azure Firewall ou appliance réseau virtuelle). Des **routes définies par l'utilisateur** (UDR) envoient le trafic de A vers C par ce routeur, avec l'option *autoriser le trafic transféré* sur les peerings ;
        - ou **Azure Virtual WAN**, qui gère le hub et le routage.
    3. **Le chevauchement.** `10.40.128.0/17` est **inclus** dans `10.40.0.0/16`. Deux réseaux appairés doivent avoir des plages **disjointes** : sinon, une adresse comme `10.40.200.5` existerait des deux côtés, et le routage serait ambigu. Azure refuse donc le peering.

## 4. Authentifier, autoriser, encadrer (30 min)

### 4.1 Vos droits

Au portail : **groupe de ressources › Contrôle d'accès (IAM) › Vérifier l'accès › Afficher mon accès**. Notez votre rôle et son étendue.

```bash
az role assignment list --assignee $(az ad signed-in-user show --query id -o tsv) --all \
  --query "[].{role:roleDefinitionName, portee:scope}" -o table
```

Vous êtes *Owner* de l'abonnement : vous avez **tous** les droits, y compris celui d'en donner. Une VM, elle, n'a aucun droit tant qu'on ne lui en attribue pas.

### 4.2 Une identité managée… sans droits

Donnez une **identité managée** à `vm-web`. C'est une identité Entra ID propre à la VM, sans mot de passe à gérer :

```bash
PID=$(az vm identity assign -g $RG -n vm-web --query systemAssignedIdentity -o tsv); echo $PID
RGID=$(az group show -n $RG --query id -o tsv)
```

Sur la VM, l'identité obtient un **jeton** auprès du service de métadonnées (IMDS), puis appelle l'API Azure :

```bash
ssh -i $SSH_KEY azureuser@$WEBIP
```

```bash
TOKEN=$(curl -s -H Metadata:true \
  "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https://management.azure.com/" \
  | python3 -c "import sys,json;print(json.load(sys.stdin)['access_token'])")
echo ${TOKEN:0:40}…

# Décoder la partie centrale du jeton (JWT)
echo $TOKEN | cut -d. -f2 | tr '_-' '/+' | base64 -d 2>/dev/null | python3 -m json.tool | head -n 25

SUB=$(curl -s -H Metadata:true "http://169.254.169.254/metadata/instance/compute/subscriptionId?api-version=2021-02-01&format=text")
RGN=$(curl -s -H Metadata:true "http://169.254.169.254/metadata/instance/compute/resourceGroupName?api-version=2021-02-01&format=text")
URL="https://management.azure.com/subscriptions/$SUB/resourceGroups/$RGN?api-version=2021-04-01"

# Appel SANS jeton
curl -s "$URL"; echo

# Appel AVEC le jeton
curl -s -H "Authorization: Bearer $TOKEN" "$URL"; echo
```

Restez connecté à la VM.

!!! question "Questions"
    1. Que répond l'API à l'appel **sans** jeton ? Quel mécanisme a refusé : authentification ou autorisation ?
    2. L'identité de la VM est-elle **authentifiée** ? Qu'est-ce qui le prouve ?
    3. Est-elle **autorisée** ? Quel code et quel message renvoie l'API à l'appel avec jeton ?

Dans un **autre terminal**, sur votre poste (`source scripts/env.sh`, puis redéfinissez `PID` et `RGID` comme ci-dessus), attribuez à l'identité le rôle *Reader* sur votre groupe :

```bash
az role assignment create --assignee-object-id $PID --assignee-principal-type ServicePrincipal \
  --role Reader --scope $RGID
```

Attendez 2 à 5 minutes (propagation du RBAC), puis, **sur la VM**, redemandez un jeton (la commande `TOKEN=…`) et refaites l'appel avec jeton. Quittez ensuite la VM (`exit`).

!!! question "Questions"
    4. Que renvoie maintenant l'API ? Qu'est-ce qui a changé : l'identité ou ses droits ?
    5. Vous avez pu attribuer ce rôle parce que vous êtes *Owner*. Un utilisateur *Contributor* l'aurait-il pu ? Cherchez `Microsoft.Authorization` dans les exclusions du rôle : `az role definition list --name Contributor --query "[0].permissions[0].notActions"`.
    6. Quel est l'intérêt d'une identité managée par rapport à une clé ou un mot de passe stocké sur la VM ?

??? success "Solution"
    1. **Sans jeton** : `401` et le code `AuthenticationFailed`, car l'en-tête `Authorization` est absent. C'est l'**authentification** qui refuse : Azure ne sait pas qui appelle.
    2. **Authentifiée, oui** : l'IMDS a délivré un jeton signé par Entra ID. Le champ `oid` du jeton décodé est l'identifiant de l'identité (`$PID`).
    3. **Autorisée, non** : `403` et le code `AuthorizationFailed`. Azure sait qui appelle, mais cette identité n'a aucun rôle sur le groupe.
    4. **Avec le rôle Reader** : l'API renvoie la description du groupe. L'identité n'a pas changé, seuls ses **droits** ont changé. Le RBAC est évalué à chaque appel, d'où le délai de propagation.
    5. **Non.** *Contributor* exclut `Microsoft.Authorization/*/Write` : il ne peut ni attribuer de rôle, ni poser de policy. Il faut *Owner*, *User Access Administrator* ou *Role Based Access Control Administrator*.
    6. **Aucun secret à stocker** : pas de clé sur le disque, rien à faire tourner, rien à faire fuiter. Le jeton est de courte durée, et l'identité disparaît avec la VM.

### 4.3 Les garde-fous (Policy)

Au TD 1, vous avez limité les **régions**. Limitez maintenant les **tailles de VM** du groupe aux deux tailles choisies par l'audit, avec la policy intégrée **Allowed virtual machine size SKUs** :

```bash
az policy assignment create -n tailles-infal200 \
  --display-name "INFAL200 · tailles de VM autorisées" \
  --scope $RGID \
  --policy cccc23c7-8427-4f53-ad12-b6a63eb452b3 \
  --params "{\"listOfAllowedSKUs\": {\"value\": [\"$VM_SIZE\", \"$VM_SIZE_MEM\"]}}"

az policy assignment list -g $RG --disable-scope-strict-match \
  --query "[].{nom:displayName, portee:scope}" -o table
```

Attendez 5 minutes, puis essayez une taille non autorisée :

```bash
az vm create -g $RG -n vm-interdite -l $LOC --image Ubuntu2404 --size Standard_D2s_v5 \
  --admin-username azureuser --ssh-key-values $SSH_KEY.pub --nsg-rule NONE --public-ip-address "" --tags td=04
```

Si la VM est créée, la policy n'est pas encore active : supprimez-la (`az vm delete -g $RG -n vm-interdite --yes`) et réessayez quelques minutes plus tard. Une erreur de **quota** (`QuotaExceeded`) ou de disponibilité (`SkuNotAvailable`) signifie la même chose : Azure vérifie la policy **avant** le quota. Une policy active refuse donc toujours en premier.

!!! tip "Gardez cette policy toute la semaine"
    Elle vous empêche de créer par erreur une VM chère : un vrai garde-fou FinOps.

!!! question "Synthèse"
    Remplissez le tableau avec les refus obtenus aujourd'hui (et au TD 1) :

    | Situation | Code d'erreur | Mécanisme (authentification, RBAC, Policy) | Qui peut lever le blocage ? |
    |---|---|---|---|
    | Appel API sans jeton | | | |
    | Appel API de la VM sans rôle | | | |
    | VM D2s_v5 | | | |
    | Région northeurope (TD 1) | | | |

??? success "Éléments de réponse"
    | Situation | Code d'erreur | Mécanisme | Qui peut lever le blocage ? |
    |---|---|---|---|
    | Appel API sans jeton | `AuthenticationFailed` (401) | Authentification | L'appelant, en présentant un jeton valide |
    | Appel API de la VM sans rôle | `AuthorizationFailed` (403) | RBAC | Un *Owner* (ou *User Access Administrator*), en attribuant un rôle |
    | VM D2s_v5 | `RequestDisallowedByPolicy` (dans une erreur `InvalidTemplateDeployment`, car `az vm create` passe par un déploiement) | Policy | Un *Owner*, en modifiant ou supprimant l'attribution `tailles-infal200` |
    | Région northeurope (TD 1) | `RequestDisallowedByPolicy` | Policy | Un *Owner* (votre policy) ou Microsoft (policy de l'offre) |

## Nettoyage

Supprimez l'attribution de rôle, puis les ressources. Les deux policies restent en place.

```bash
az role assignment delete --assignee $PID --role Reader --scope $RGID
bash scripts/nettoyage.sh
```

## Ce qu'il faut retenir

- Les règles NSG par défaut **autorisent tout le trafic interne** du VNet : il faut refuser explicitement.
- Les **ASG** expriment la sécurité par rôle ; le **peering** n'est **pas transitif**.
- Une identité peut être **authentifiée** sans être **autorisée** ; RBAC dit **qui** peut faire quoi, Policy dit **ce qui** est permis.
