#!/usr/bin/env bash
# Audit du compte Azure for Students pour INFAL200 : connexion, groupe, droits, policies,
# tailles de VM, quotas, fournisseurs de ressources.
# Usage : bash scripts/audit.sh
# Ne crée ni ne modifie aucune ressource Azure. Écrit seulement le fichier local .infal200.env
# (RG, LOC, VM_SIZE, VM_SIZE_MEM), relu par  source scripts/env.sh.

G='\033[0;32m'; Y='\033[1;33m'; R='\033[0;31m'; B='\033[1;34m'; N='\033[0m'
ok()   { echo -e "  ${G}✔${N} $1"; }
warn() { echo -e "  ${Y}⚠${N} $1"; }
err()  { echo -e "  ${R}✘${N} $1"; }
sec()  { echo -e "\n${B}== $1 ==${N}"; }

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
CONF="$ROOT/.infal200.env"
# Une valeur exportée dans le terminal l'emporte sur le fichier, qui l'emporte sur le défaut.
_RG=${RG:-} _LOC=${LOC:-}
# shellcheck source=/dev/null
[[ -f "$CONF" ]] && source "$CONF"
RG=${_RG:-${RG:-rg-infal200}}
LOC=${_LOC:-${LOC:-francecentral}}

# Tailles candidates, de la préférée à la moins préférée.
#   VM_SIZE     : VM des TD 2 à 6 (1 ou 2 vCPU, au moins 1 Go).
#   VM_SIZE_MEM : VM de supervision du TD 6 (au moins 4 Go pour Prometheus et Grafana).
# v7 : performance fixe. B v2 : burstable (crédit CPU), moins cher. La série B v1 (B1s, B2s…)
# est fermée aux nouveaux abonnements depuis juillet 2026 : inutile de la tester.
CAND_SIZE="Standard_F1als_v7 Standard_B2ats_v2 Standard_B2ts_v2 Standard_D2als_v7"
CAND_SIZE_MEM="Standard_F1as_v7 Standard_B2als_v2 Standard_D2als_v7 Standard_B2as_v2"

# shellcheck source=az-wsl.sh
source "$(dirname "${BASH_SOURCE[0]}")/az-wsl.sh"   # az Windows appelé depuis WSL

sec "1 · Connexion"
if ! SUB_ID=$(az account show --query id -o tsv 2>/dev/null); then err "Non connecté : az login"; exit 1; fi
ok "Utilisateur : $(az account show --query user.name -o tsv)"
ok "Abonnement  : $(az account show --query name -o tsv) ( $SUB_ID )"
NSUB=$(az account list --query "length(@)" -o tsv)
[[ "$NSUB" -gt 1 ]] && warn "$NSUB abonnements visibles : vérifiez que l'abonnement ci-dessus est celui des TD (az account set --subscription <ID>)"
OFFRE=$(az rest --method get --url "https://management.azure.com/subscriptions/$SUB_ID?api-version=2022-12-01" --query "subscriptionPolicies.quotaId" -o tsv 2>/dev/null)
if [[ -n "$OFFRE" ]]; then
  ok "Type d'offre : $OFFRE"
  [[ "$OFFRE" == *Student* ]] || warn "Ce n'est pas une offre Azure for Students : les TD fonctionnent, mais le crédit et les limites diffèrent"
fi

sec "2 · Groupe de ressources"
if ! RG_LOC=$(az group show -n "$RG" --query location -o tsv 2>/dev/null); then
  err "Le groupe « $RG » n'existe pas. Créez-le (TD 0, section 5) :  az group create -n $RG -l $LOC"
  exit 1
fi
ok "Groupe : $RG ($RG_LOC)"
NB=$(az resource list -g "$RG" --query "length(@)" -o tsv)
[[ "$NB" == "0" ]] && ok "Groupe vide" || warn "$NB ressource(s) déjà présente(s)"
BUDGET=$(az rest --method get --url "https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$RG/providers/Microsoft.Consumption/budgets?api-version=2023-05-01" --query "value[0].{n:name, m:properties.amount}" -o tsv 2>/dev/null)
[[ -n "$BUDGET" ]] && ok "Budget : $BUDGET" || warn "Aucun budget lisible sur le groupe (TD 0, section 5)"

sec "3 · Mes droits"
ME=$(az ad signed-in-user show --query id -o tsv 2>/dev/null)
if [[ -n "$ME" ]]; then
  az role assignment list --assignee "$ME" --all --query "[].{role:roleDefinitionName, portee:scope}" -o table 2>/dev/null || warn "Lecture des attributions impossible"
else
  warn "Identifiant utilisateur non lisible : consultez « Contrôle d'accès (IAM) » au portail"
fi

sec "4 · Policies qui s'appliquent au groupe"
POL=$(az policy assignment list -g "$RG" --disable-scope-strict-match -o json 2>/dev/null)
if [[ -z "$POL" ]]; then warn "Lecture des policies impossible"; else
  echo "$POL" | python3 -c '
import sys, json
for a in json.load(sys.stdin):
    print("  -", a.get("displayName") or a.get("name"))
    for k, v in (a.get("parameters") or {}).items():
        val = v.get("value") if isinstance(v, dict) else v
        if isinstance(val, list):
            print("      ", k, ":", ", ".join(map(str, val))[:300])
'
fi
echo "  (Azure for Students : la liste des régions autorisées par Microsoft apparaît ici."
echo "   Si $LOC n'y est pas : export LOC=<région de la liste>  puis relancez l'audit.)"

sec "5 · Tailles de VM dans $LOC"
echo "  (Lecture du catalogue de la région : jusqu'à une minute.)"
NAMES=$(printf "'%s'," $CAND_SIZE $CAND_SIZE_MEM); NAMES=${NAMES%,}
SKUS=$(az vm list-skus -l "$LOC" --resource-type virtualMachines \
  --query "[?contains([$NAMES], name)].{n:name, f:family, r:restrictions[?type=='Location'].reasonCode, cpu:capabilities[?name=='vCPUs'].value|[0], mem:capabilities[?name=='MemoryGB'].value|[0]}" \
  -o json 2>/dev/null)
USAGE=$(az vm list-usage -l "$LOC" --query "[].{n:name.value, u:currentValue, l:limit}" -o json 2>/dev/null)
# Choisit, pour chaque liste, la première taille présente, sans restriction de région, avec du quota.
CHOIX=$(SKUS="${SKUS:-[]}" USAGE="${USAGE:-[]}" python3 - "$CAND_SIZE" "$CAND_SIZE_MEM" <<'PY'
import json, os, sys
skus = {s["n"]: s for s in json.loads(os.environ["SKUS"])}
usage = {u["n"].lower(): u for u in json.loads(os.environ["USAGE"])}
total = usage.get("cores", {"u": 0, "l": 0})
def libre(q): return int(q["l"]) - int(q["u"])
choix = []
for role, cands in (("VM_SIZE", sys.argv[1].split()), ("VM_SIZE_MEM", sys.argv[2].split())):
    print(f"  Candidates pour {role} :", file=sys.stderr)
    retenu = ""
    for c in cands:
        s = skus.get(c)
        if not s:
            print(f"  \033[0;31m✘\033[0m {c} : absente de la région", file=sys.stderr); continue
        cpu, mem = int(s["cpu"]), s["mem"]
        if s["r"]:
            print(f"  \033[1;33m⚠\033[0m {c} ({cpu} vCPU, {mem} Go) : refusée ({s['r'][0]})", file=sys.stderr); continue
        fam = usage.get(s["f"].lower())
        if fam is None or libre(fam) < cpu or libre(total) < cpu:
            lim = fam["l"] if fam else "?"
            print(f"  \033[1;33m⚠\033[0m {c} ({cpu} vCPU, {mem} Go) : quota insuffisant (famille {s['f']} : limite {lim})", file=sys.stderr); continue
        print(f"  \033[0;32m✔\033[0m {c} ({cpu} vCPU, {mem} Go) : disponible", file=sys.stderr)
        if not retenu: retenu = c
    choix.append(retenu)
print(" ".join(x or "-" for x in choix))
PY
)
VM_SIZE=${CHOIX%% *}; VM_SIZE_MEM=${CHOIX##* }
[[ "$VM_SIZE" == "-" ]] && VM_SIZE=""; [[ "$VM_SIZE_MEM" == "-" ]] && VM_SIZE_MEM=""
[[ -n "$VM_SIZE" ]] && ok "VM_SIZE     = $VM_SIZE" || err "Aucune taille utilisable pour VM_SIZE dans $LOC : essayez une autre région (export LOC=…)"
[[ -n "$VM_SIZE_MEM" ]] && ok "VM_SIZE_MEM = $VM_SIZE_MEM" || err "Aucune taille utilisable pour VM_SIZE_MEM dans $LOC : le TD 6 utilisera VM_SIZE"
[[ -z "$VM_SIZE_MEM" ]] && VM_SIZE_MEM=$VM_SIZE

sec "6 · Quota de vCPU dans $LOC"
# cores = total régional ; lowPriorityCores = Spot (TD 3) ; familles des tailles candidates
az vm list-usage -l "$LOC" --query "[?contains(['cores','lowPriorityCores','StandardFalsv7Family','StandardFasv7Family','StandardDalsv7Family','standardBasv2Family','standardBsv2Family'], name.value)].{quota:localName, utilise:currentValue, limite:limit}" -o table 2>/dev/null || warn "Quotas illisibles"

sec "7 · Fournisseurs de ressources utilisés par les TD"
A_ENREGISTRER=""
for P in Microsoft.Compute Microsoft.Network Microsoft.Storage Microsoft.Insights Microsoft.OperationalInsights Microsoft.App Microsoft.Sql Microsoft.ManagedIdentity; do
  S=$(az provider show -n "$P" --query registrationState -o tsv 2>/dev/null)
  case "$S" in
    Registered)  ok "$P" ;;
    Registering) warn "$P : enregistrement en cours (quelques minutes)" ;;
    *)           err "$P : ${S:-état illisible}"; A_ENREGISTRER="$A_ENREGISTRER $P" ;;
  esac
done
[[ -n "$A_ENREGISTRER" ]] && echo "     Enregistrez-les (TD 0, section 5) :  for P in$A_ENREGISTRER; do az provider register -n \$P; done"

sec "Résumé"
if [[ -n "$VM_SIZE" ]]; then
  cat > "$CONF" <<EOF
# Écrit par scripts/audit.sh le $(date '+%Y-%m-%d %H:%M'). Relu par : source scripts/env.sh
RG=$RG
LOC=$LOC
VM_SIZE=$VM_SIZE
VM_SIZE_MEM=$VM_SIZE_MEM
EOF
  ok "Configuration enregistrée dans .infal200.env : RG=$RG LOC=$LOC VM_SIZE=$VM_SIZE VM_SIZE_MEM=$VM_SIZE_MEM"
  echo "  Rechargez vos variables :  source scripts/env.sh"
else
  err "Configuration non enregistrée : aucune taille de VM utilisable dans $LOC."
fi
