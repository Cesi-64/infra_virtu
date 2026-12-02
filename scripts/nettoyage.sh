#!/usr/bin/env bash
# Supprime TOUTES les ressources du groupe des TD, sans supprimer le groupe lui-même
# (son budget, créé au TD 0, est rattaché au groupe).
#
# Usage : bash scripts/nettoyage.sh
#   Le groupe visé est $RG s'il est exporté, sinon celui de .infal200.env (écrit par l'audit),
#   sinon rg-infal200. Pour confirmer, il faut taper le NOM du groupe.
#   Les policies posées aux TD 1 et 4 ne sont pas des ressources : elles restent en place
#   (garde-fous de la semaine).
set -euo pipefail
# shellcheck source=az-wsl.sh
source "$(dirname "${BASH_SOURCE[0]}")/az-wsl.sh"   # az Windows appelé depuis WSL

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
if [[ -z "${RG:-}" && -f "$ROOT/.infal200.env" ]]; then
  # shellcheck source=/dev/null
  source "$ROOT/.infal200.env"
fi
RG=${RG:-rg-infal200}

az group show -n "$RG" >/dev/null 2>&1 || { echo "Groupe « $RG » introuvable dans l'abonnement actif." >&2; exit 1; }

echo "Abonnement : $(az account show --query name -o tsv)"
echo "Groupe de ressources visé : $RG"
az resource list -g "$RG" --query "[].{nom:name, type:type}" -o table

COUNT=$(az resource list -g "$RG" --query "length(@)" -o tsv)
if [[ "$COUNT" == "0" ]]; then echo "Rien à supprimer."; exit 0; fi

# Ressources sans tag « td » : peut-être pas créées pendant les TD
NOTAG=$(az resource list -g "$RG" --query "length([?tags.td==null])" -o tsv)
if [[ "$NOTAG" != "0" ]]; then
  echo "Attention : $NOTAG ressource(s) sans tag « td » (disques, cartes réseau créés automatiquement… ou autre chose ?)."
fi

read -r -p "Pour supprimer ces $COUNT ressources, tapez le nom du groupe ($RG) : " R
[[ "$R" == "$RG" ]] || { echo "Annulé."; exit 0; }

# Plusieurs passes : certaines ressources dépendent d'autres (NIC avant VNet, VM avant disque…).
for pass in 1 2 3 4; do
  IDS=$(az resource list -g "$RG" --query "[].id" -o tsv)
  [[ -z "$IDS" ]] && break
  echo "Passe $pass…"
  # shellcheck disable=SC2086
  az resource delete --ids $IDS --only-show-errors >/dev/null 2>&1 || true
  sleep 10
done

LEFT=$(az resource list -g "$RG" --query "length(@)" -o tsv)
if [[ "$LEFT" == "0" ]]; then
  echo "Groupe vide."
else
  echo "Il reste $LEFT ressource(s) : relancez le script ou supprimez-les au portail."
  az resource list -g "$RG" --query "[].{nom:name, type:type}" -o table
fi
