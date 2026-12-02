# TD 1 · Consoles et organisation

**Durée** : 1 h 45 · **Coût** : < 0,01 € · **Cours** : partie 1 (acteurs, hiérarchie, outils de pilotage)

## Objectifs

- Se repérer dans le portail Azure.
- Faire la même opération au portail puis en Azure CLI.
- Poser des tags et estimer un coût avec la calculatrice.
- Transposer les notions vers AWS et Google Cloud.

## 1. Tour du portail (20 min)

Ouvrez votre **groupe de ressources** et repérez les éléments suivants :

| Menu | Ce qu'on y trouve | Question |
|---|---|---|
| Vue d'ensemble | Abonnement, région, tags | Le groupe a-t-il des tags ? |
| Contrôle d'accès (IAM) | Attributions de rôles | Qui a quels droits sur ce groupe ? |
| Stratégies (Policies) | Règles appliquées | Lesquelles viennent de l'offre Azure for Students ? |
| Gestion des coûts › Analyse | Consommation | Combien avez-vous consommé ? |
| Journal d'activité | Opérations de gestion | Que s'est-il passé depuis la création du groupe ? |
| Déploiements | Historique des déploiements | Vide pour l'instant |

Ouvrez ensuite **Contrôle d'accès (IAM) › Vérifier l'accès › Afficher mon accès**.

!!! question "Question"
    Vous êtes *Owner*. Ce rôle vous permet-il d'ajouter un collègue sur votre groupe de ressources ? Et le rôle *Contributor* ? Cherchez la réponse dans la description des deux rôles (onglet *Rôles*).

??? success "Solution"
    - **Owner : oui.** Il a tous les droits, y compris `Microsoft.Authorization/*` : il peut attribuer des rôles, donc ajouter un collègue sur le groupe.
    - **Contributor : non.** Il peut créer et supprimer toutes les ressources, mais sa définition **exclut** `Microsoft.Authorization/*/Write` (et `Delete`). Il ne peut ni attribuer de rôle, ni poser de policy.

    Pour donner des droits sans tout donner, il existe *User Access Administrator* et *Role Based Access Control Administrator*.

## 2. Un compte de stockage au portail (15 min)

1. **Créer une ressource › Compte de stockage**.
2. Groupe de ressources : le vôtre. Nom : `st<vos initiales><4 chiffres>` (unique au monde, minuscules et chiffres).
3. Région : **France Central**. Performances : **Standard**. Redondance : **LRS**.
4. Onglet **Avancé** : vérifiez que *Autoriser l'accès anonyme aux blobs* est **désactivé**.
5. Onglet **Étiquettes (tags)** : ajoutez `td=01` et `owner=<votre prénom>`.
6. **Vérifier + créer**, puis observez le **modèle** (*Télécharger un modèle pour l'automatisation*) : c'est le JSON envoyé à Azure Resource Manager.
7. Une fois créé, ouvrez le compte, puis supprimez-le.

!!! info "Ce que vous venez de voir"
    Le portail n'est qu'une interface : il génère un modèle ARM et l'envoie à l'API. Azure CLI, Terraform ou Bicep font la même chose.

## 3. La même chose en CLI (25 min)

```bash
source scripts/env.sh
ST=st$RANDOM$RANDOM                      # nom unique

# Créer
az storage account create -g $RG -n $ST -l $LOC \
  --sku Standard_LRS --kind StorageV2 \
  --allow-blob-public-access false \
  --tags td=01 owner=$USER

# Lire
az storage account show -g $RG -n $ST --query "{nom:name, region:location, sku:sku.name, tags:tags}" -o json
az resource list -g $RG -o table

# Ajouter un tag sans écraser les autres
az tag update --resource-id $(az storage account show -g $RG -n $ST --query id -o tsv) \
  --operation merge --tags cc=CC-1024

# Supprimer
az storage account delete -g $RG -n $ST --yes
```

!!! warning "`update --tags` remplace, `--operation merge` ajoute"
    `az group update --tags …` **remplace** tous les tags d'un groupe : ceux qui n'apparaissent pas dans la commande disparaissent. Pour ajouter un tag sans perdre les autres, utilisez `az tag update --operation merge`, comme ci-dessus.

### Exercice : requêtes JMESPath

Avec `az vm list-sizes -l $LOC`, écrivez une commande qui affiche, sous forme de tableau, le **nom**, le **nombre de vCPU** et la **mémoire** des tailles dont le nom se termine par `_v7`.

??? success "Solution"
    ```bash
    az vm list-sizes -l $LOC \
      --query "[?ends_with(name,'_v7')].{taille:name, vcpu:numberOfCores, memoireMo:memoryInMB}" -o table
    ```

### Exercice : poser un garde-fou (Policy)

Vous êtes *Owner* : rien ne vous empêche de créer une ressource dans n'importe quelle région autorisée par l'offre. Posez votre propre garde-fou sur le groupe, avec la policy intégrée **Allowed locations** :

```bash
RGID=$(az group show -n $RG --query id -o tsv)

az policy assignment create -n regions-infal200 \
  --display-name "INFAL200 · régions autorisées" \
  --scope $RGID \
  --policy e56962a6-4747-49cd-b67b-bf8b01975c4c \
  --params "{\"listOfAllowedLocations\": {\"value\": [\"$LOC\"]}}"
```

Une nouvelle attribution de policy met **quelques minutes** à s'appliquer. Attendez 5 minutes, puis essayez de créer un compte de stockage dans une autre région :

```bash
az storage account create -g $RG -n st$RANDOM$RANDOM -l northeurope --sku Standard_LRS
```

Si la création réussit, la policy n'est pas encore active : supprimez le compte (`az storage account delete`) et réessayez quelques minutes plus tard.

!!! question "Questions"
    1. Quel est le code d'erreur ? Quelle policy est en cause : la vôtre, ou celle de l'offre Azure for Students ? Où le message l'indique-t-il ?
    2. Est-ce une erreur d'**authentification**, d'**autorisation** RBAC ou de **policy** ?
    3. Vous êtes *Owner* : pouvez-vous lever ce blocage ? Et un utilisateur *Contributor* sur le groupe ?

??? success "Solution"
    1. **`RequestDisallowedByPolicy`.** Le message cite l'attribution en cause : `regions-infal200` si c'est la vôtre, ou une attribution posée par Microsoft si l'offre refuse déjà `northeurope`.
    2. **Une policy.** Vous êtes authentifié, et votre rôle vous autorise à créer un compte de stockage. C'est la **règle** posée sur le groupe qui refuse la région.
    3. **La levée du blocage.** Vous, oui : un *Owner* peut supprimer l'attribution. Un *Contributor* ne le peut pas, car il n'a pas le droit d'écrire des attributions de policy (`Microsoft.Authorization/policyAssignments/write`). C'est ce qui fait d'une policy un vrai garde-fou dans une équipe.

!!! tip "Gardez cette policy toute la semaine"
    Elle vous évite de créer une ressource dans une mauvaise région par erreur. Le nettoyage ne la supprime pas, car une attribution de policy n'est pas une ressource du groupe.

## 4. Estimer avant de créer (25 min)

Ouvrez la [calculatrice de prix Azure](https://azure.microsoft.com/pricing/calculator/) et estimez le coût **mensuel** de l'architecture suivante, région France Central, paiement à l'utilisation :

- 2 VM Linux `D2als_v7` allumées en permanence, disque SSD Standard 32 Go chacune ;
- 1 Load Balancer Standard avec 5 règles ;
- 1 compte de stockage Blob LRS chaud, 100 Go ;
- 1 base Azure SQL Database, niveau Basic.

Puis comparez :

1. Les mêmes VM allumées **10 h par jour, 5 jours sur 7**.
2. Les mêmes VM en **réservation 1 an**.

!!! question "À rendre"
    Un tableau des trois scénarios et le pourcentage d'économie de chacun. Ce tableau resservira au TD 8.

??? success "Éléments de réponse"
    Ordres de grandeur en France Central (décembre 2026). Vérifiez vos propres chiffres dans la calculatrice : les prix changent.

    | Poste | À la demande, 24 h sur 24 |
    |---|---|
    | 2 VM `D2als_v7` (≈ 0,086 €/h × 730 h) | ≈ 125 € |
    | 2 disques SSD Standard 32 Go (E4) | ≈ 5 € |
    | Load Balancer Standard, 5 règles | ≈ 20 € (hors données traitées) |
    | Blob LRS chaud, 100 Go | ≈ 2 € |
    | Azure SQL Basic | ≈ 5 € |
    | **Total** | **≈ 155 €** |

    | Scénario | Total mensuel | Économie |
    |---|---|---|
    | À la demande, 24 h sur 24 | ≈ 155 € | — |
    | VM 10 h par jour, 5 jours sur 7 (≈ 217 h au lieu de 730 h) | ≈ 70 € | ≈ 55 % |
    | VM en réservation 1 an (≈ −35 à −40 % sur les VM) | ≈ 110 € | ≈ 30 % |

    Points à relever :

    - l'extinction ne réduit que le **calcul** : disques, Load Balancer, stockage et base restent facturés ;
    - la réservation ne s'applique qu'aux VM, et elle se paie **même si la VM est éteinte**. Les deux leviers ne se cumulent donc pas bien : on réserve ce qui tourne en permanence, on éteint le reste.

## 5. Transposer vers AWS et Google (15 min)

Complétez le tableau suivant (aidez-vous du cours et de la documentation des fournisseurs) :

| Ce que vous avez fait sur Azure | AWS | Google Cloud |
|---|---|---|
| Groupe de ressources | | |
| Compte de stockage + conteneur | | |
| Rôle *Contributor* sur un groupe | | |
| Policy « régions autorisées » | | |
| Calculatrice de prix | | |

??? success "Éléments de réponse"
    | Azure | AWS | Google Cloud |
    |---|---|---|
    | Groupe de ressources | Tags, ou un compte dédié | Projet |
    | Compte de stockage + conteneur | Bucket S3 | Bucket Cloud Storage |
    | *Contributor* sur un groupe | Politique IAM limitée par tags ou compte dédié | Rôle *Editor* sur un projet |
    | Policy « régions autorisées » | SCP (AWS Organizations) | Organization Policy `gcp.resourceLocations` |
    | Calculatrice | AWS Pricing Calculator | Google Cloud Pricing Calculator |

## Nettoyage

```bash
bash scripts/nettoyage.sh
```

La policy `regions-infal200` reste en place : c'est voulu.

## Ce qu'il faut retenir

- Portail, CLI et IaC passent tous par **Azure Resource Manager**.
- Une erreur peut venir de l'**authentification**, du **RBAC** ou d'une **policy** : savoir lire le message.
- Toujours **estimer** avant de créer.
