# TD 0 · Prendre son compte

**Durée** : 1 h · **Coût** : 0 € · **Cours** : partie 1 (organisation des ressources)

## Objectifs

- Activer son abonnement **Azure for Students** et se connecter au portail et à Azure CLI.
- Vérifier son identité, son tenant et son abonnement.
- Préparer l'abonnement pour la semaine : groupe de ressources, fournisseurs, **budget**.
- Vérifier ce que l'offre permet (régions, tailles de VM, quotas) avant de commencer les TD.

## 1. Activer Azure for Students (10 min)

1. Ouvrez [azure.microsoft.com/fr-fr/free/students](https://azure.microsoft.com/fr-fr/free/students/) et cliquez sur **Commencer gratuitement**.
2. Connectez-vous avec un compte Microsoft, puis vérifiez votre statut d'étudiant avec votre **adresse e-mail de l'école**.
3. Validez l'inscription. Aucune carte bancaire n'est demandée.

!!! info "Ce que vous obtenez"
    - Un **abonnement** à votre nom, dont vous êtes **Owner** (propriétaire) : vous pouvez tout créer, tout supprimer et donner des droits.
    - Un **crédit** en dollars, valable 12 mois. Quand il est épuisé, l'abonnement est **désactivé**, et rien ne vous est facturé. Mais vous ne pourrez plus faire les TD : économisez-le.
    - Des **limites fixées par Microsoft** pour l'offre : liste de régions autorisées, quota de vCPU faible, certaines tailles de VM indisponibles. La section 7 les vérifie.

!!! warning "Si l'inscription échoue"
    École non reconnue, adresse refusée, abonnement déjà utilisé : prévenez l'intervenant dès maintenant. En attendant, travaillez en binôme.

## 2. Première connexion et MFA (5 min)

1. Ouvrez une fenêtre de **navigation privée** et allez sur [portal.azure.com](https://portal.azure.com).
2. Connectez-vous avec le compte utilisé à la section 1.
3. Si Azure le demande, enregistrez une méthode MFA : installez **Microsoft Authenticator** (ou une autre application d'authentification) et scannez le QR code. Microsoft impose la MFA pour gérer Azure, au portail comme en CLI.
4. Menu **Abonnements** : vérifiez que l'abonnement **Azure for Students** apparaît, à l'état **Actif**.

!!! info "Pourquoi une navigation privée ?"
    Vous avez peut-être déjà une session Microsoft (école, entreprise, compte personnel). La navigation privée évite de mélanger les comptes.

## 3. Azure CLI (10 min)

Deux possibilités :

=== "Sur votre poste (recommandé)"

    Installez Azure CLI ([documentation](https://learn.microsoft.com/cli/azure/install-azure-cli)), puis :

    ```bash
    az login
    ```

    Une fenêtre de navigateur s'ouvre pour l'authentification (avec MFA). Si le CLI vous propose une liste d'abonnements, choisissez **Azure for Students**.

    !!! tip "Sous Windows avec WSL"
        Installez de préférence Azure CLI **dans WSL** : `curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash`. Ensuite, `which az` doit donner `/usr/bin/az`.

        Si `which az` donne `/mnt/c/…`, c'est le Azure CLI installé sous Windows. Il fonctionne quand même, à une condition : faire `source scripts/env.sh` dans chaque nouveau terminal. Ce script corrige les accents, les fins de ligne et les chemins de fichiers. Il est aussi plus lent.

=== "Azure Cloud Shell"

    Dans le portail, cliquez sur l'icône **Cloud Shell** (`>_`) en haut, choisissez **Bash**, puis **« Aucun compte de stockage requis »**. Vous êtes déjà connecté.

    Attention :

    - votre adresse IP vue depuis Cloud Shell n'est pas celle de votre poste ;
    - sans compte de stockage, Cloud Shell **oublie** vos fichiers à la fin de la session, y compris la clé SSH des TD. Terminez chaque TD dans la même session, ou supprimez les VM avant de fermer Cloud Shell.

## 4. Vérifier son compte (5 min)

Avant d'aller plus loin, vérifiez que vous êtes connecté avec **le bon compte**, dans **le bon tenant** et sur **le bon abonnement** :

```bash
# Qui suis-je, dans quel tenant, sur quel abonnement ?
az account show \
  --query "{utilisateur:user.name, tenant:tenantId, domaine:tenantDefaultDomain, abonnement:name, idAbonnement:id, etat:state}" \
  -o table

# Tous les abonnements visibles avec ce compte
az account list --query "[].{abonnement:name, id:id, tenant:tenantId, defaut:isDefault}" -o table
```

| Valeur affichée | Ce qu'il faut obtenir |
|---|---|
| `utilisateur` | Le compte utilisé à la section 1 |
| `abonnement` | `Azure for Students` |
| `etat` | `Enabled` |
| `defaut` | `True` sur l'abonnement Azure for Students |

Notez l'**ID du tenant** et l'**ID de l'abonnement** : ils serviront au TD 2 (Terraform) et au TD 8.

!!! warning "Si une valeur ne correspond pas"
    - **Autre utilisateur** : vous êtes connecté avec un autre compte (école, entreprise). Faites `az logout`, puis `az login` en choisissant le bon compte.
    - **Autre abonnement par défaut** : sélectionnez le bon avec `az account set --subscription <ID_ABONNEMENT>`.
    - **`No subscriptions found`** ou **`etat` différent de `Enabled`** : l'activation de la section 1 n'est pas terminée, ou le crédit est épuisé. Vérifiez au portail (menu **Abonnements**) et prévenez l'intervenant.

## 5. Préparer l'abonnement (15 min)

### Le groupe de ressources

Toutes les ressources des TD iront dans **un seul** groupe, `rg-infal200` :

```bash
az group create -n rg-infal200 -l francecentral
```

Si `francecentral` est refusée (`RequestDisallowedByPolicy`), votre offre ne l'autorise pas. Prenez une région européenne de la liste affichée par l'audit (section 7), puis faites `export LOC=<région>` avant de relancer la commande avec `-l $LOC`.

### Les fournisseurs de ressources

Un abonnement neuf n'a pas tous ses **fournisseurs de ressources** enregistrés. Enregistrez ceux dont les TD ont besoin. L'opération prend quelques minutes, en arrière-plan :

```bash
for P in Microsoft.Compute Microsoft.Network Microsoft.Storage Microsoft.Insights \
         Microsoft.OperationalInsights Microsoft.App Microsoft.Sql Microsoft.ManagedIdentity; do
  az provider register -n $P -o none
done
```

### Le budget

Un **budget** vous prévient quand vos dépenses approchent d'un seuil. Au portail : **Groupes de ressources › rg-infal200 › Gestion des coûts › Budgets › Ajouter**.

| Champ | Valeur |
|---|---|
| Nom | `budget-infal200` |
| Période de réinitialisation | Mensuelle |
| Montant | 10 € (ou l'équivalent dans la devise affichée) |
| Alertes | Coût **réel** à 50 %, 80 % et 100 % |
| Destinataires | Votre adresse e-mail |

!!! warning "Un budget alerte, il ne bloque pas"
    Le budget envoie des e-mails, avec plusieurs heures de retard sur la consommation réelle. Il n'arrête aucune ressource. Seul le **nettoyage** à la fin de chaque TD protège votre crédit. Vous analyserez ce budget au TD 8.

!!! note "Si le menu Budgets n'est pas disponible"
    Certaines offres limitent la gestion des coûts. Dans ce cas, suivez simplement votre crédit (section 8) au début de chaque TD.

## 6. Récupérer les TD (5 min)

```bash
git clone <URL_DU_DEPOT> infal200-td
cd infal200-td
source scripts/env.sh
```

`env.sh` définit vos variables. Au premier lancement, il crée aussi une **clé SSH dédiée aux TD**, `~/.ssh/infal200`, que les VM utiliseront à la place de vos clés personnelles. `VM_SIZE` n'est pas encore connue : l'audit va la choisir.

```text
RG          = rg-infal200
LOC         = francecentral
VM_SIZE     = non définie : lancez  bash scripts/audit.sh  puis relancez ce script
VM_SIZE_MEM = non définie : lancez  bash scripts/audit.sh  puis relancez ce script
MYIP        = 203.0.113.42
SSH_KEY     = /home/vous/.ssh/infal200
```

## 7. Auditer son compte (10 min)

```bash
bash scripts/audit.sh
source scripts/env.sh
```

Le script ne crée aucune ressource. Il affiche :

- votre identité, votre abonnement et le type d'offre ;
- votre groupe de ressources, son contenu et son budget ;
- vos rôles et les **policies** qui s'appliquent, dont la liste des régions autorisées par l'offre ;
- les **tailles de VM** candidates et leur disponibilité dans la région ;
- le **quota de vCPU** ;
- l'état des **fournisseurs de ressources**.

Il choisit enfin deux tailles de VM disponibles pour votre compte, et les enregistre avec `RG` et `LOC` dans le fichier `.infal200.env` :

- `VM_SIZE` pour toutes les VM des TD ;
- `VM_SIZE_MEM`, avec au moins 4 Go de mémoire, pour la VM de supervision du TD 6.

Après le `source scripts/env.sh`, vérifiez que `VM_SIZE` et `VM_SIZE_MEM` sont définies. À partir de maintenant, `source scripts/env.sh` suffit dans chaque nouveau terminal.

!!! warning "Si aucune taille n'est utilisable"
    L'audit l'indique en rouge. Votre offre n'a pas de capacité pour ces tailles dans la région. Choisissez une autre région de la liste autorisée (section 4 de l'audit), faites `export LOC=<région>` et relancez l'audit. Si le groupe a été créé dans une autre région, ce n'est pas grave : un groupe peut contenir des ressources de n'importe quelle région.

!!! question "À noter dans votre compte rendu"
    1. Quel est votre rôle, et sur quelle étendue (*scope*) ?
    2. Quelles policies s'appliquent ? Qui les a posées ? Que limitent-elles ?
    3. Combien de vCPU pouvez-vous utiliser en même temps ? Combien de VM de taille `$VM_SIZE` cela représente-t-il ?
    4. Tous les fournisseurs sont-ils enregistrés ? Sinon, relancez l'audit dans quelques minutes.

??? success "Éléments de réponse"
    1. **Owner**, sur l'étendue `/subscriptions/<ID_ABONNEMENT>`. Le rôle est **hérité** par tout ce que contient l'abonnement : le groupe `rg-infal200` et ses ressources.
    2. **Les policies de l'offre.** Vous voyez au moins celles posées par **Microsoft** pour Azure for Students, à l'étendue de l'abonnement, dont la liste des **régions autorisées**. Une initiative de sécurité par défaut (Microsoft Defender for Cloud) peut aussi apparaître : elle **audite** sans rien bloquer. Vos propres policies arriveront aux TD 1 et 4.
    3. **Le nombre de VM.** Lisez la ligne *Total Regional vCPUs* (`cores`) de la section 6, puis divisez la limite par le nombre de vCPU de `$VM_SIZE`, affiché à la section 5. Par exemple, une limite de 6 vCPU permet 6 VM de 1 vCPU ou 3 VM de 2 vCPU. Le quota de la **famille** de la taille peut être plus bas : c'est le plus petit des deux qui compte.
    4. **Les fournisseurs.** Un fournisseur à l'état `Registering` sera prêt dans quelques minutes. S'il reste `NotRegistered`, relancez la boucle `az provider register` de la section 5.

## 8. Suivre son crédit (5 min)

Au portail : **Abonnements › Azure for Students › Vue d'ensemble**. Vous y voyez le crédit restant et sa date de fin. Le solde se lit aussi sur [microsoftazuresponsorships.com](https://www.microsoftazuresponsorships.com/Balance).

Notez le crédit restant **aujourd'hui** : vous le comparerez à celui de la fin de semaine au TD 8.

!!! tip "Le crédit est votre premier tableau de bord FinOps"
    Les coûts apparaissent avec plusieurs heures de retard. Une VM oubliée le week-end peut consommer une bonne partie du crédit avant que vous ne le voyiez.

## Ce qu'il faut retenir

- Un compte Azure = une **identité** (Entra ID) + des **droits** (RBAC) sur une **étendue** + des **garde-fous** (Policy).
- Owner de votre abonnement, vous n'êtes limité que par les règles de l'offre : à vous de poser vos propres garde-fous (budget, policies aux TD 1 et 4).
- La MFA est obligatoire pour gérer Azure.
- Avant tout TD : `source scripts/env.sh`.
