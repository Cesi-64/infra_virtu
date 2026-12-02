# CLAUDE.md · Dépôt INFAL200 (TD Azure)

Ce fichier donne le contexte à Claude quand il travaille en local sur ce dépôt (relecture, tests des TD sur Azure, corrections).

## Le projet

- Module **INFAL200 · Expertise des infrastructures virtuelles et cloud** (CESI, cursus MICSI, 5 jours).
- Ce dépôt contient les **TD** : un guide MkDocs (`docs/`) et les fichiers utilisés par les élèves. Le cours lui-même est un PowerPoint séparé, qui n'est pas dans le dépôt.
- Les TD sont faits **uniquement sur Azure**. AWS et GCP sont traités en cours, pas en TD.
- L'auteur est enseignant. Tout le contenu destiné aux élèves est rédigé **en français**.

## Structure

| Chemin | Rôle |
|---|---|
| `mkdocs.yml` | Configuration du site (thème Material, navigation par jour) |
| `docs/tdNN-*.md` | Un énoncé par TD (TD 0 à TD 9) |
| `docs/annexes/` | Aide-mémoire Azure CLI, dépannage |
| `docs/stylesheets/extra.css` | Mise en page pleine largeur, **ne pas la supprimer** |
| `scripts/env.sh` | À **sourcer** : définit `RG`, `LOC`, `VM_SIZE`, `VM_SIZE_MEM`, `MYIP` (valeurs exportées > `.infal200.env` > défauts) et `SSH_KEY` (clé dédiée `~/.ssh/infal200`, créée si absente) |
| `scripts/audit.sh` | Audit du compte, en lecture seule côté Azure (offre, groupe, budget, droits, policies, tailles, quotas, fournisseurs). Choisit `VM_SIZE` et `VM_SIZE_MEM` et les écrit avec `RG` et `LOC` dans `.infal200.env` (ignoré par git) |
| `scripts/nettoyage.sh` | Vide le groupe de ressources, après confirmation par son nom, sans supprimer le groupe ni son budget |
| `scripts/az-wsl.sh` | Chargé par les trois scripts ci-dessus. Il n'agit que si `az` est le CLI **Windows** appelé depuis WSL (`/mnt/c/…`) : il force l'UTF-8, retire les `\r` et traduit les chemins de fichiers absolus en chemins Windows (`wslpath -w`). Il n'a aucun effet sous Linux, macOS ou Cloud Shell. |
| `td02/`, `td03/`, `td05/`, `td06/` | Fichiers des TD qui en ont besoin (cloud-init, Docker, SQL, Prometheus/Grafana) |
| `terraform/td02/` | Variante Terraform du TD 2 (bonus, **pas encore validée** sur un vrai compte) |
| `enseignant/` | Éléments de correction : **ne jamais les publier**, à retirer avant de rendre le dépôt public |

Seuls les TD qui ont des fichiers ont un dossier à la racine. C'est voulu : ne pas créer `td00/`, `td01/`, etc.

## Contexte Azure : les abonnements Azure for Students

Chaque élève utilise **son propre abonnement Azure for Students**, activé au TD 0. Il n'y a **aucun outil de distribution de comptes**.

- L'élève est **Owner** de son abonnement : il peut tout créer, tout supprimer, attribuer des rôles et poser des policies.
- Un seul groupe de ressources pour toute la semaine : `rg-infal200`, créé au TD 0.
- Crédit en dollars, valable 12 mois, sans carte bancaire. Crédit épuisé : abonnement désactivé, rien n'est facturé.
- Limites fixées par **Microsoft** pour l'offre : liste de régions autorisées (policy visible dans l'audit), quota de vCPU faible, tailles parfois indisponibles (`NotAvailableForSubscription`).
- Fournisseurs de ressources : **non garantis** sur un abonnement neuf. Le TD 0 les enregistre (`az provider register`), l'audit vérifie.
- **Budget** créé par l'élève au TD 0, sur le groupe (10 €, alertes à 50, 80 et 100 %). Il alerte, il ne bloque pas. Le TD 8 l'analyse.
- **Garde-fous posés par l'élève**, qui restent toute la semaine :
  - TD 1 : policy intégrée *Allowed locations* (`e56962a6-4747-49cd-b67b-bf8b01975c4c`), attribution `regions-infal200`, limitée à `$LOC` ;
  - TD 4 : policy intégrée *Allowed virtual machine size SKUs* (`cccc23c7-8427-4f53-ad12-b6a63eb452b3`), attribution `tailles-infal200`, limitée à `$VM_SIZE` et `$VM_SIZE_MEM`.
- **Tailles de VM** : jamais écrites en dur dans un TD. On utilise `$VM_SIZE` (toutes les VM) et `$VM_SIZE_MEM` (au moins 4 Go, `vm-mon` du TD 6). L'audit choisit la première taille disponible et avec du quota parmi :
  - `VM_SIZE` : `Standard_F1als_v7`, `Standard_B2ats_v2`, `Standard_B2ts_v2`, `Standard_D2als_v7` ;
  - `VM_SIZE_MEM` : `Standard_F1as_v7`, `Standard_B2als_v2`, `Standard_D2als_v7`, `Standard_B2as_v2`.

### Règles absolues

1. **Ne jamais ouvrir le port 22 (ou 3389) à tout Internet.** Utiliser `$MYIP` comme source.
2. **Toujours nettoyer** à la fin d'un test : `bash scripts/nettoyage.sh`.
3. **Ne pas supprimer le groupe `rg-infal200`** : il porte le budget, et les policies des TD 1 et 4 y sont attribuées.
4. **Toujours passer `-g $RG`** et vérifier `RG` (et l'abonnement actif) avant toute commande destructive. `nettoyage.sh` exige de taper le nom du groupe : **ne pas retirer cette confirmation**.
5. **Tags** : poser `--tags td=NN` sur chaque ressource créée. Pour ajouter un tag sans écraser les autres : `az tag update --operation merge`.
6. Toute modification d'un TD doit fonctionner quelle que soit la taille choisie par l'audit (1 ou 2 vCPU, v7 ou B v2). Par exemple, `stress-ng --cpu 0` charge tous les vCPU.

### Faits Azure dont dépendent les TD

- **Accès sortant par défaut** : depuis le 31 mars 2026, les nouveaux VNet ont des sous-réseaux **privés**. Une VM sans IP publique n'a pas Internet sans NAT Gateway, sans IP publique ou sans règle de sortie de Load Balancer (voir le TD 3).
- **Série B v1 retirée** le 15 novembre 2028, et fermée aux nouveaux abonnements depuis juillet 2026 : l'audit ne la propose pas. Le crédit CPU de la série B reste expliqué dans un encadré du TD 2 (la série B v2, burstable, peut être choisie par l'audit).
- **Restrictions de SKU** : seules celles de type `Location` empêchent de créer une VM sans zone. Une restriction de type `Zone` n'interdit que les déploiements zonaux, et les TD n'en font pas.
- **cloud-init en ASCII** : `az vm create --custom-data` encode le fichier en latin-1 (constaté avec le CLI Windows ; `·` devient l'octet `0xB7`). Avec un accent, cloud-init rejette le YAML (`Failed loading yaml blob`), ignore tout le fichier, et `cloud-init status` affiche quand même `done`. Les fichiers `td*/cloud-init*.yaml` ne doivent contenir **aucun caractère non ASCII**, commentaires compris. Terraform (`filebase64`) n'est pas concerné.
- **Tailles sans `d`** (`F1als_v7`, `B2ats_v2`…) : **pas de disque temporaire** (TD 2, section 5).
- **Spot** fonctionne sur les tailles v7 et B v2, avec un quota séparé (`lowPriorityCores`). Au TD 3, on crée une vraie VM Spot et on simule une éviction (`az vm simulate-eviction`).
- **TD 4** : l'identité managée de `vm-web` reçoit d'abord un `403 AuthorizationFailed` (aucun rôle), puis un `200` après l'attribution de *Reader*. Un appel sans jeton donne `401 AuthenticationFailed`. La VM `Standard_D2s_v5` est refusée par la policy `tailles-infal200`.
- **Données (TD 5)** : on utilise la **clé** du compte de stockage, pour éviter le délai de propagation d'un rôle de données. Azure SQL est en niveau Basic, avec une variante PostgreSQL sur VM.
- **Log Analytics (TD 6)** : l'espace de travail est créé dans le groupe de l'élève.

## Commandes

```bash
pip install -r requirements.txt
mkdocs serve                 # http://127.0.0.1:8000
mkdocs build --strict        # doit passer sans erreur avant tout livrable
bash -n scripts/*.sh         # syntaxe des scripts
shellcheck scripts/*.sh      # si disponible
```

Le bandeau « Warning from the Material for MkDocs team » (MkDocs 2.0) n'est pas une erreur de build.

Pour tester un TD sur Azure :

```bash
az login
az account set --subscription <ID>  # si plusieurs abonnements
export RG=<groupe>                   # seulement si le groupe de test n'est pas rg-infal200
bash scripts/audit.sh                # écrit .infal200.env
source scripts/env.sh
# … dérouler l'énoncé docs/tdNN-*.md commande par commande …
bash scripts/nettoyage.sh
```

Pendant un test, relever pour chaque TD :

- les commandes qui échouent, avec le **code d'erreur exact** ;
- les options CLI obsolètes ou renommées ;
- les images ou versions introuvables ;
- les durées réelles et le coût observé.

Corriger ensuite l'énoncé. Ne pas contourner le problème sur le compte.

## Conventions de rédaction

- **Français**, avec des phrases courtes et le vouvoiement pour les élèves.
- **Structure de chaque TD** :
  - en-tête : **Durée** · **Coût** · **Cours** (partie du cours liée) ;
  - `## Objectifs` ;
  - sections numérotées avec leur durée, par exemple `## 2. Le VM Scale Set (20 min)` ;
  - `## Nettoyage` ;
  - `## Ce qu'il faut retenir`.
- **Admonitions Material** :
  - `!!! question` pour les questions du compte rendu ;
  - `!!! warning` et `!!! danger` pour les risques ;
  - `!!! info` pour les explications ;
  - `!!! tip` pour les astuces ;
  - `!!! note` pour les cas particuliers d'une offre (Spot refusé, analyse des coûts limitée…).
- **Commandes** :
  - blocs `bash`, une option importante par ligne avec `\` ;
  - variables `$RG`, `$LOC`, `$VM_SIZE`, `$VM_SIZE_MEM`, `$MYIP` ;
  - tag `--tags td=NN` sur chaque ressource créée ;
  - clé SSH : toujours `--ssh-key-values $SSH_KEY.pub` à la création et `ssh -i $SSH_KEY` / `scp -i $SSH_KEY` ensuite. **Jamais `--generate-ssh-keys`**, qui réutilise `~/.ssh/id_rsa.pub`, la clé personnelle de l'utilisateur.
- **Ressources** :
  - taille `$VM_SIZE`, ou `$VM_SIZE_MEM` quand il faut 4 Go (TD 6), image `Ubuntu2404` ;
  - noms préfixés par type : `vm-`, `vnet-`, `snet-`, `nsg-`, `lb-`, `st…` (compte de stockage).
- **Coûts** : rester de l'ordre de 1 à 2 € pour toute la semaine par élève. Repère : F1als_v7 ≈ 0,065 €/h en `francecentral` (décembre 2026), B2ats_v2 ≈ 0,01 €/h. Les coûts des en-têtes sont calculés sur F1als_v7. Toute ressource facturée à l'heure (NAT Gateway, IP publique, SQL, Log Analytics) est signalée dans l'énoncé et supprimée en fin de TD.
- **Versions à jour en 2026**, à revérifier avant de les modifier :
  - images Docker de `td06/docker-compose.yml` : Prometheus v3.5.0, node-exporter v1.9.1, Grafana 12.1.0 ;
  - Terraform `azurerm ~> 4`.
- **Ne pas inventer** d'option CLI ou de comportement Azure. En cas de doute, vérifier dans la documentation Microsoft (learn.microsoft.com) ou par `az <cmd> --help`, et le signaler.

## Ce qu'il ne faut pas faire

- Pas de secrets dans le dépôt : ni ID de tenant ou d'abonnement réels, ni mot de passe, ni clé, ni `.tfstate`, ni `.infal200.env`.
- Ne pas déplacer les éléments de correction de `enseignant/` dans `docs/`.
- Ne pas modifier `docs/stylesheets/extra.css` sans raison : l'enseignant veut le guide en **pleine largeur**.
- Ne pas exécuter de commande destructive sur Azure sans avoir affiché `RG` et obtenu une confirmation.
