#!/usr/bin/env bash
# À lancer avec : source scripts/env.sh   (dans chaque nouveau terminal)
# Définit RG (groupe de ressources), LOC (région), VM_SIZE et VM_SIZE_MEM (tailles de VM),
# MYIP (votre adresse IP publique) et SSH_KEY (clé SSH dédiée aux TD, créée si besoin).
#
# Ordre de priorité pour chaque variable :
#   1. une valeur déjà exportée dans le terminal (export RG=…) ;
#   2. le fichier .infal200.env, écrit par  bash scripts/audit.sh ;
#   3. une valeur par défaut (RG=rg-infal200, LOC=francecentral).

# shellcheck source=az-wsl.sh
source "$(dirname "${BASH_SOURCE[0]}")/az-wsl.sh"   # az Windows appelé depuis WSL

_ENV_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
_ENV_RG=${RG:-} _ENV_LOC=${LOC:-} _ENV_SIZE=${VM_SIZE:-} _ENV_SIZE_MEM=${VM_SIZE_MEM:-}
if [[ -f "$_ENV_ROOT/.infal200.env" ]]; then
  # shellcheck source=/dev/null
  source "$_ENV_ROOT/.infal200.env"
fi
export RG=${_ENV_RG:-${RG:-rg-infal200}}
export LOC=${_ENV_LOC:-${LOC:-francecentral}}
export VM_SIZE=${_ENV_SIZE:-${VM_SIZE:-}}
export VM_SIZE_MEM=${_ENV_SIZE_MEM:-${VM_SIZE_MEM:-}}
unset _ENV_ROOT _ENV_RG _ENV_LOC _ENV_SIZE _ENV_SIZE_MEM

if ! az account show >/dev/null 2>&1; then
  echo "Vous n'êtes pas connecté : lancez d'abord  az login" >&2
  return 1 2>/dev/null || exit 1
fi

if ! az group show -n "$RG" >/dev/null 2>&1; then
  echo "Le groupe « $RG » n'existe pas dans l'abonnement actif ($(az account show --query name -o tsv))." >&2
  echo "Créez-le (TD 0, section 5) :  az group create -n $RG -l $LOC" >&2
  return 1 2>/dev/null || exit 1
fi

# Adresse IP publique du poste (à ne pas utiliser depuis Cloud Shell : ce serait l'IP de Cloud Shell)
MYIP=$(curl -s --max-time 5 https://api.ipify.org || true)
export MYIP

# Clé SSH dédiée aux TD : on ne dépose jamais vos clés personnelles sur les VM.
export SSH_KEY="$HOME/.ssh/infal200"
if [[ ! -f "$SSH_KEY" ]]; then
  mkdir -p -m 700 "$HOME/.ssh"
  ssh-keygen -t rsa -b 4096 -N "" -C "infal200" -f "$SSH_KEY" -q
  echo "Clé SSH dédiée aux TD créée : $SSH_KEY (et $SSH_KEY.pub)"
fi

echo "RG          = $RG"
echo "LOC         = $LOC"
echo "VM_SIZE     = ${VM_SIZE:-non définie : lancez  bash scripts/audit.sh  puis relancez ce script}"
echo "VM_SIZE_MEM = ${VM_SIZE_MEM:-non définie : lancez  bash scripts/audit.sh  puis relancez ce script}"
echo "MYIP        = ${MYIP:-inconnue (ouvrez https://api.ipify.org dans votre navigateur)}"
echo "SSH_KEY     = $SSH_KEY"
