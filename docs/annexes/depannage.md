# Dépannage

## Messages d'erreur fréquents

| Erreur | Cause probable | Que faire |
|---|---|---|
| `docker` introuvable, `cloud-init status` à `done` | cloud-init a ignoré le fichier : `Failed loading yaml blob` dans `/var/log/cloud-init.log`, souvent à cause d'un accent (le CLI encode `--custom-data` en latin-1) | Fichier cloud-init sans accents, puis recréer la VM |
| `permission denied … docker.sock` | Session SSH ouverte avant que cloud-init n'ajoute `azureuser` au groupe `docker` | `exit`, puis se reconnecter (pas de `sudo docker`) |
| `AuthorizationFailed` (403) | L'identité qui appelle n'a pas de rôle suffisant (identité managée sans rôle au TD 4, mauvais abonnement actif) | Vérifier `az account show` et le groupe ciblé (`-g $RG`) |
| `RequestDisallowedByPolicy` | Une policy refuse : la vôtre (`regions-infal200`, `tailles-infal200`) ou celle de l'offre Azure for Students (régions) | Utiliser `$LOC` et `$VM_SIZE` ; l'audit (section 4) liste les policies et les régions autorisées |
| `MissingSubscriptionRegistration` | Le fournisseur de ressources n'est pas enregistré dans l'abonnement | `az provider register -n <fournisseur>` (TD 0, section 5), attendre `Registered`, relancer |
| `QuotaExceeded` / `OperationNotAllowed` (cores) | Quota de vCPU atteint | Supprimer ou désallouer des VM d'un TD précédent |
| `SkuNotAvailable` | Taille indisponible dans la région ou la zone | Relancer `bash scripts/audit.sh` : il choisit une autre taille disponible |
| `NotAvailableForSubscription` (audit, section 5) | Taille fermée à votre abonnement dans la région (série B v1 sur un abonnement récent, par exemple) | L'audit écarte ces tailles ; si aucune ne convient, `export LOC=<autre région autorisée>` et relancer l'audit |
| `StorageAccountAlreadyTaken` | Nom de compte de stockage déjà pris dans le monde | Ajouter des chiffres aléatoires (`$RANDOM`) |
| `No subscriptions found` | Abonnement Azure for Students pas encore activé, ou mauvais compte | Vérifier au portail (menu **Abonnements**), `az logout` puis `az login` |
| SSH : `Permission denied (publickey)` | VM créée avec une autre clé (`--generate-ssh-keys`, autre session Cloud Shell) ou `ssh` lancé sans `-i $SSH_KEY` | `ssh -i $SSH_KEY …` ; sinon, redéposer la clé : `az vm user update -g $RG -n <vm> -u azureuser --ssh-key-value "$(cat $SSH_KEY.pub)"` |
| SSH : `Connection timed out` | NSG fermé, mauvaise IP source, VM éteinte | Vérifier `$MYIP` (pas celle de Cloud Shell) et la règle NSG |
| `apt` ou Docker ne télécharge rien | Sous-réseau privé sans sortie Internet | Ajouter une IP publique ou une NAT Gateway (TD 3) |
| Abonnement désactivé (`ReadOnlyDisabledSubscription`) | Crédit Azure for Students épuisé, ou 12 mois écoulés | Prévenir l'intervenant ; continuer en binôme |
| Sous WSL : accents illisibles, `UnicodeDecodeError`, ou `$RG` qui « n'existe pas » alors qu'il est bien là | WSL appelle le Azure CLI **Windows** (`which az` donne `/mnt/c/…`) : sortie en cp1252 et fins de ligne `\r\n` | `source scripts/env.sh` corrige `az` pour ce terminal (à refaire dans chaque nouveau terminal). Solution durable : installer Azure CLI dans WSL, `curl -sL https://aka.ms/InstallAzureCLIDeb \| sudo bash` |
| Script : « Le groupe rg-infal200 n'existe pas » | Groupe pas encore créé, ou autre abonnement actif | `az account show`, puis `az group create -n rg-infal200 -l $LOC` (TD 0) |
| `VM_SIZE` vide dans les commandes | Audit pas lancé, ou nouveau terminal sans `source scripts/env.sh` | `bash scripts/audit.sh` puis `source scripts/env.sh` |

## Lire une erreur Azure

Les erreurs d'Azure Resource Manager ont toujours la même forme :

```json
{ "error": { "code": "RequestDisallowedByPolicy",
             "message": "Resource 'vm1' was disallowed by policy. ...",
             "target": "vm1" } }
```

Le **code** indique le mécanisme : authentification, autorisation (RBAC), policy, quota ou validation.

## Retrouver ce qui s'est passé

```bash
az monitor activity-log list -g $RG --offset 2h \
  --query "[?status.value=='Failed'].{heure:eventTimestamp, op:operationName.localizedValue, msg:properties.statusMessage}" -o table
```

## Tout remettre à zéro

```bash
bash scripts/nettoyage.sh
```
