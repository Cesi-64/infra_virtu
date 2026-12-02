# INFAL200 · Travaux dirigés

Bienvenue dans les TD du module **Expertise des infrastructures virtuelles et cloud**. Chaque jour, le cours alterne avec un ou deux TD sur **Azure**.

## Votre environnement

Chaque élève travaille sur **son propre abonnement Azure for Students**, activé au [TD 0](td00-compte.md) :

| Élément | Valeur |
|---|---|
| Identifiant | Votre compte Microsoft, vérifié avec l'adresse e-mail de l'école |
| Abonnement | **Azure for Students** : un crédit valable 12 mois, sans carte bancaire |
| Rôle | *Owner* de l'abonnement : vous pouvez tout créer, tout supprimer et donner des droits |
| Groupe de ressources | `rg-infal200`, créé au TD 0 : **toutes** les ressources des TD y vont |
| Région | `francecentral` par défaut, si l'offre l'autorise |
| Tailles de VM | Choisies par l'audit du TD 0 selon ce que votre offre permet : `$VM_SIZE` et `$VM_SIZE_MEM` |
| Crédit | Abonnement désactivé quand il est épuisé : rien n'est facturé, mais les TD s'arrêtent |

!!! danger "Trois règles à respecter"
    1. **Nettoyez à la fin de chaque TD** : `bash scripts/nettoyage.sh`. Une VM oubliée le week-end consomme une bonne partie de votre crédit. Rien ne l'arrêtera à votre place.
    2. **N'ouvrez jamais un port d'administration (22, 3389) à tout Internet** : limitez-le à votre adresse IP.
    3. **Ne supprimez pas le groupe `rg-infal200`** : le nettoyage le vide, mais le garde, avec son budget et vos policies.

## Les TD

| Jour | TD | Thème | Durée | Coût estimé |
|---|---|---|---|---|
| 1 | [TD 0](td00-compte.md) | Prendre son compte, MFA, Azure CLI, audit | 45 min | 0 € |
| 1 | [TD 1](td01-consoles.md) | Portail, CLI, organisation, tags, calculatrice | 1 h 45 | < 0,01 € |
| 2 | [TD 2](td02-vm-docker.md) | VM Linux et conteneur Docker | 1 h 30 | 0,10 à 0,15 € |
| 2 | [TD 3](td03-elasticite.md) | VM Scale Set, auto-scaling, Spot, serverless | 2 h | 0,35 à 0,50 € |
| 3 | [TD 4](td04-reseau-iam.md) | VNet, NSG, peering, IAM et Policy | 2 h | 0,25 à 0,40 € |
| 3 | [TD 5](td05-donnees.md) | Blob Storage, Azure SQL | 1 h 45 | 0,05 à 0,35 € |
| 4 | [TD 6](td06-supervision.md) | Azure Monitor, Prometheus, Grafana | 2 h | 0,25 à 0,45 € |
| 4 | [TD 7](td07-logirest.md) | Étude de cas : migration de Logirest | 2 h 30 | 0 € |
| 5 | [TD 8](td08-finops.md) | Analyser sa propre facture | 1 h 30 | 0 € |
| 5 | [TD 9](td09-quiz.md) | Quiz AZ-900 et Cloud Practitioner | 1 h | 0 € |

## Conventions

Les commandes sont écrites pour **Bash** (Linux, macOS, WSL, ou Azure Cloud Shell en mode Bash). Elles utilisent les variables définies au TD 0 par `source scripts/env.sh` :

| Variable | Contenu |
|---|---|
| `$RG` | Votre groupe de ressources (`rg-infal200`) |
| `$LOC` | La région (`francecentral` par défaut) |
| `$VM_SIZE` | La taille des VM, choisie par l'audit |
| `$VM_SIZE_MEM` | Une taille avec au moins 4 Go de mémoire (TD 6) |
| `$MYIP` | L'adresse IP publique de votre poste |

!!! tip "Variables perdues ?"
    Une nouvelle fenêtre de terminal oublie les variables. Relancez `source scripts/env.sh` à la racine du dépôt : il relit le fichier `.infal200.env` écrit par l'audit et retrouve votre adresse IP.

!!! info "Lien avec le cours"
    Chaque TD rappelle les notions du support PowerPoint qu'il met en pratique. Les noms AWS et Google équivalents sont indiqués pour transposer.
