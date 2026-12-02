# TD 5 · Bases de données et stockage

**Durée** : 1 h 45 · **Coût** : 0,05 à 0,35 € · **Cours** : partie 6 (stockage objet, bases managées)

## Objectifs

- Créer un stockage objet **privé** et y donner un accès **temporaire** (SAS).
- Protéger les données : suppression réversible, versions, cycle de vie.
- Créer une base **Azure SQL** managée et s'y connecter.
- Comparer **managé** et **autogéré**.

!!! info "Équivalences"
    Blob Storage ≈ Amazon **S3** ≈ Google **Cloud Storage** · Azure SQL Database ≈ Amazon **RDS** for SQL Server ≈ Google **Cloud SQL**.

## Partie A · Stockage objet (50 min)

### 1. Un compte et un conteneur privés

```bash
source scripts/env.sh
export ST=st$RANDOM$RANDOM; echo $ST

az storage account create -g $RG -n $ST -l $LOC \
  --sku Standard_LRS --kind StorageV2 --access-tier Hot \
  --allow-blob-public-access false --min-tls-version TLS1_2 --tags td=05

# Clé du compte, pour la suite du TD (en production : Entra ID plutôt que la clé)
export AZURE_STORAGE_ACCOUNT=$ST
export AZURE_STORAGE_KEY=$(az storage account keys list -g $RG -n $ST --query "[0].value" -o tsv)

az storage container create -n factures
az storage blob upload-batch -d factures -s td05/fichiers
az storage blob list -c factures --query "[].{nom:name, taille:properties.contentLength, niveau:properties.blobTier}" -o table
```

Essayez d'ouvrir un fichier dans le navigateur :

```bash
echo "https://$ST.blob.core.windows.net/factures/facture-1.txt"
```

!!! question "Question"
    Quelle erreur obtenez-vous ? Pourquoi est-ce le comportement souhaité ?

??? success "Solution"
    Le navigateur affiche une erreur XML : `PublicAccessNotPermitted` (« Public access is not permitted on this storage account »), car le compte a été créé avec `--allow-blob-public-access false`. Sur un compte qui autoriserait l'accès anonyme, mais avec un conteneur privé, on obtiendrait `ResourceNotFound`.

    C'est le comportement souhaité : des factures ne doivent **jamais** être lisibles par quiconque connaît l'URL. Un stockage objet est privé par défaut. On donne ensuite un accès précis : un SAS, ou un rôle de données.

!!! note "Pourquoi la clé du compte ?"
    Pour utiliser `--auth-mode login`, il faut un rôle de **données** (*Storage Blob Data Contributor*). Être *Owner* ne suffit pas : ce rôle donne les droits de **gestion**, pas l'accès aux données. Vous pourriez vous l'attribuer (comme au TD 4), mais la propagation prend plusieurs minutes. Pour aller vite, on utilise ici la clé du compte. En entreprise, on **désactive** l'accès par clé et on utilise Entra ID avec des rôles de données.

### 2. Un accès temporaire : le SAS

```bash
FIN=$(date -u -d "+60 minutes" '+%Y-%m-%dT%H:%MZ' 2>/dev/null || date -u -v+60M '+%Y-%m-%dT%H:%MZ')
SAS=$(az storage blob generate-sas -c factures -n facture-1.txt --permissions r --expiry $FIN --https-only -o tsv)
echo "https://$ST.blob.core.windows.net/factures/facture-1.txt?$SAS"
```

Ouvrez cette URL : le fichier s'affiche. Générez ensuite un SAS qui expire dans **2 minutes** et vérifiez qu'il ne fonctionne plus après.

!!! question "Questions"
    1. Décomposez l'URL du SAS : que signifient `sp`, `se`, `spr`, `sig` ?
    2. Comment **révoquer** un SAS avant son expiration ? (Indice : il est signé avec la clé du compte.)

??? success "Solution"
    1. **Les paramètres du SAS :**
        - `sp` (*signed permissions*) : les droits, ici `r` (lecture) ;
        - `se` (*signed expiry*) : la date d'expiration, en UTC ;
        - `spr` (*signed protocol*) : `https` seulement, grâce à `--https-only` ;
        - `sig` : la **signature** HMAC de tous les autres paramètres, calculée avec la clé du compte. Modifier un paramètre (prolonger `se`, par exemple) rend la signature invalide.

        On voit aussi `sv` (version de l'API) et `sr` (type de ressource : `b` pour un blob).
    2. **Révoquer un SAS.** Un SAS n'est enregistré nulle part : Azure vérifie seulement sa signature. Pour le révoquer avant `se`, il faut **renouveler la clé** qui l'a signé (`az storage account keys renew -g $RG -n $ST --key primary`). Cela invalide **tous** les SAS signés avec cette clé. Deux solutions plus fines :
        - une **stratégie d'accès stockée** sur le conteneur : le SAS y fait référence, et supprimer la stratégie le révoque ;
        - un **SAS de délégation d'utilisateur**, signé avec Entra ID et non avec la clé du compte. On le révoque en révoquant les clés de délégation.

### 3. Protéger les données

```bash
# Suppression réversible des blobs et des conteneurs (7 jours) + versions
az storage account blob-service-properties update -g $RG -n $ST \
  --enable-delete-retention true --delete-retention-days 7 \
  --enable-container-delete-retention true --container-delete-retention-days 7 \
  --enable-versioning true

az storage blob delete -c factures -n facture-2.txt
az storage blob list -c factures --include d --query "[].{nom:name, supprime:deleted}" -o table
az storage blob undelete -c factures -n facture-2.txt
```

Ajoutez une règle de **cycle de vie** : passage en *Cool* après 30 jours, en *Archive* après 180 jours, suppression après 7 ans.

```bash
cat > /tmp/cycle.json <<'EOF'
{ "rules": [ { "enabled": true, "name": "factures-cycle", "type": "Lifecycle",
  "definition": {
    "filters": { "blobTypes": ["blockBlob"], "prefixMatch": ["factures/"] },
    "actions": { "baseBlob": {
      "tierToCool":    { "daysAfterModificationGreaterThan": 30 },
      "tierToArchive": { "daysAfterModificationGreaterThan": 180 },
      "delete":        { "daysAfterModificationGreaterThan": 2555 } } } } } ] }
EOF
az storage account management-policy create -g $RG --account-name $ST --policy @/tmp/cycle.json
```

Changez à la main le niveau d'un fichier et observez :

```bash
az storage blob set-tier -c factures -n facture-3.txt --tier Archive
az storage blob download -c factures -n facture-3.txt -f /tmp/f3.txt
```

!!! question "Questions"
    1. Pourquoi le téléchargement du fichier archivé échoue-t-il ? Que faudrait-il faire, et combien de temps cela prendrait-il ?
    2. Calculez (calculatrice) le coût mensuel de **1 To** de factures en Hot, Cool et Archive. Pour des factures consultées une fois par an, quel niveau choisir ?

??? success "Solution"
    1. **Un blob archivé est hors ligne.** Le téléchargement échoue avec `BlobArchived` (409). Il faut d'abord le **réhydrater**, en le repassant en *Hot* ou *Cool* : `az storage blob set-tier -c factures -n facture-3.txt --tier Hot --rehydrate-priority Standard`. La réhydratation prend **jusqu'à 15 heures** en priorité *Standard*, et souvent moins d'une heure en priorité *High*, plus chère.
    2. **Le coût mensuel de 1 To.** En ordre de grandeur pour du LRS en France Central : environ 20 € en *Hot*, 10 € en *Cool* et 2 € en *Archive*. Vérifiez dans la calculatrice. En revanche, la **lecture** coûte de plus en plus cher du chaud vers le froid. Les niveaux froids imposent aussi une **durée minimale** : 30 jours en *Cool*, 180 jours en *Archive*. Pour des factures lues une fois par an et conservées 7 ans, **Archive** est le bon choix, si l'on accepte quelques heures d'attente pour les relire. Sinon, choisissez *Cold* ou *Cool*. C'est exactement ce que fait la règle de cycle de vie.

## Partie B · Base de données managée (45 min)

!!! warning "Vérifier le fournisseur"
    `az provider show -n Microsoft.Sql --query registrationState -o tsv` doit afficher `Registered` (TD 0). Sinon, passez directement à la **variante PostgreSQL** plus bas.

### 4. Créer un serveur et une base Azure SQL

Le niveau **Basic** (5 DTU) coûte moins d'un centime par heure : idéal pour un TD.

```bash
export SQLSRV=sql-$RANDOM$RANDOM
export SQLPWD="Td5-$(openssl rand -hex 6)!"; echo "Mot de passe : $SQLPWD"

az sql server create -g $RG -n $SQLSRV -l $LOC \
  --admin-user sqladmin --admin-password "$SQLPWD" --minimal-tls-version 1.2
# az sql server create n'a pas d'option --tags : on ajoute le tag ensuite
az tag update --resource-id $(az sql server show -g $RG -n $SQLSRV --query id -o tsv) \
  --operation merge --tags td=05

az sql db create -g $RG -s $SQLSRV -n produits --service-objective Basic --backup-storage-redundancy Local --tags td=05

# Pare-feu : votre IP seulement
az sql server firewall-rule create -g $RG -s $SQLSRV -n mon-poste \
  --start-ip-address $MYIP --end-ip-address $MYIP
```

### 5. Se connecter et créer une table

=== "Éditeur de requêtes du portail"

    Ouvrez la base **produits › Éditeur de requêtes**, connectez-vous avec `sqladmin` et le mot de passe, puis collez le contenu de `td05/schema.sql`.

=== "sqlcmd"

    `sqlcmd` est préinstallé dans Cloud Shell (pensez alors à autoriser l'IP de Cloud Shell dans le pare-feu).

    ```bash
    sqlcmd -S $SQLSRV.database.windows.net -d produits -U sqladmin -P "$SQLPWD" -i td05/schema.sql
    ```

Explorez ensuite au portail :

- **Sauvegardes** : jusqu'à quelle date pouvez-vous restaurer (PITR) ?
- **Calcul + stockage** : quels autres niveaux existent (vCore, serverless) ?
- **Sécurité** : le chiffrement **TDE** est-il actif ?

!!! question "Questions"
    1. Qu'avez-vous eu à faire pour installer, sauvegarder et sécuriser cette base ? Qu'auriez-vous dû faire sur une VM ?
    2. Le pare-feu est au niveau du **serveur logique** : que se passe-t-il si un collègue essaie de se connecter depuis chez lui ?
    3. Comment interdire tout accès public et passer par le réseau privé ? (Cours : Private Endpoint.)

??? success "Solution"
    1. **Presque rien.** Deux commandes et une règle de pare-feu. Les **sauvegardes** sont automatiques, avec restauration à un instant donné sur 7 jours en Basic. Le **chiffrement TDE** est actif par défaut. Les **correctifs** et la haute disponibilité locale sont gérés par Azure. Sur une VM, il aurait fallu installer et mettre à jour le moteur et l'OS, écrire et tester les sauvegardes, configurer le chiffrement, superviser le disque et organiser la haute disponibilité.
    2. **Un collègue chez lui est refusé.** Son IP n'est pas dans les règles du serveur logique. Le message d'erreur indique `Client with IP address '…' is not allowed to access the server`. Il faut ajouter une règle pour son IP, ce qui ne convient ni à des IP qui changent ni à beaucoup d'utilisateurs.
    3. **Supprimer l'accès public.** Créez un **Private Endpoint** du serveur dans un sous-réseau du VNet. Le serveur reçoit une IP privée et une zone DNS privée `privatelink.database.windows.net`. Désactivez ensuite l'accès public (`az sql server update -g $RG -n $SQLSRV --enable-public-network false`). Les clients passent par le VNet, un VPN ou ExpressRoute.

### 6. Variante ou comparaison : PostgreSQL autogéré

Si Azure SQL n'est pas disponible, ou pour comparer, lancez PostgreSQL dans un conteneur sur une VM :

```bash
az vm create -g $RG -n vm-pg -l $LOC --image Ubuntu2404 --size $VM_SIZE \
  --admin-username azureuser --ssh-key-values $SSH_KEY.pub --nsg-rule NONE \
  --custom-data td02/cloud-init.yaml --tags td=05
az network nsg rule create -g $RG --nsg-name vm-pgNSG -n ssh-mon-ip --priority 100 \
  --access Allow --protocol Tcp --direction Inbound --source-address-prefixes $MYIP/32 --destination-port-ranges 22
PGIP=$(az vm show -g $RG -n vm-pg -d --query publicIps -o tsv)
scp -i $SSH_KEY td05/schema-postgres.sql azureuser@$PGIP:~
ssh -i $SSH_KEY azureuser@$PGIP cloud-init status --wait   # Docker installé, groupe docker pris en compte à la connexion suivante
ssh -i $SSH_KEY azureuser@$PGIP
```

```bash
docker run -d --name pg -e POSTGRES_PASSWORD=td5 -v pgdata:/var/lib/postgresql/data postgres:17
sleep 5
docker exec -i pg psql -U postgres < schema-postgres.sql
exit
```

!!! question "Comparaison managé / autogéré"
    Complétez pour les deux solutions : sauvegarde, restauration à un instant donné, haute disponibilité, correctifs, supervision, chiffrement, effort d'exploitation, coût mensuel estimé.

??? success "Éléments de réponse"
    | Critère | Azure SQL (managé) | PostgreSQL sur VM (autogéré) |
    |---|---|---|
    | Sauvegarde | Automatique, comprise dans le prix | À écrire (`pg_dump`, instantanés de disque) et à tester |
    | Restauration à un instant donné | Oui, 7 jours en Basic (jusqu'à 35 jours) | Seulement si l'on archive les journaux WAL |
    | Haute disponibilité | Comprise ; zones et géoréplication en option | À construire : réplica, bascule, deuxième VM |
    | Correctifs | Appliqués par Azure | OS, Docker et moteur à mettre à jour vous-même |
    | Supervision | Métriques et alertes intégrées | Agent ou exporter à installer (TD 6) |
    | Chiffrement | TDE actif par défaut, TLS imposé | Disque chiffré par Azure ; TLS et chiffrement de la base à configurer |
    | Effort d'exploitation | Faible : schéma, accès, coûts | Élevé : toute la pile |
    | Coût mensuel (ordre de grandeur) | ≈ 5 € (Basic) | Prix de la VM et du disque (≈ 50 € pour `F1als_v7` 24 h sur 24), plus votre temps |

    Le managé coûte moins en exploitation et souvent moins tout court pour une petite base. L'autogéré se justifie pour une version, une extension ou un réglage que le service managé ne propose pas.

## Nettoyage

```bash
unset AZURE_STORAGE_KEY AZURE_STORAGE_ACCOUNT
bash scripts/nettoyage.sh
```

## Ce qu'il faut retenir

- Un stockage objet est **privé par défaut** ; on partage avec des **SAS** courts ou des rôles de données.
- Suppression réversible, versions et cycle de vie protègent **et** réduisent les coûts.
- Une base **managée** fournit sauvegardes, chiffrement et correctifs ; on garde la main sur le schéma et les accès.
