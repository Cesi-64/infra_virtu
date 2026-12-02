#!/usr/bin/env bash
# Adaptateur pour WSL quand « az » est le Azure CLI installé sous Windows (/mnt/c/…).
# Chargé automatiquement par env.sh, audit.sh et nettoyage.sh. Ne fait rien sous Linux,
# macOS ou Azure Cloud Shell.
#
# Le az Windows, appelé depuis WSL, pose trois problèmes :
#   1. sortie en cp1252 et non en UTF-8 (accents illisibles, JSON qui ne se lit plus) ;
#   2. fins de ligne \r\n : RG=$(az … -o tsv) donne « rg-xxx\r » et tout échoue ensuite ;
#   3. il ne sait pas lire un chemin Linux absolu (/home/…), comme --ssh-key-values $SSH_KEY.pub.
# La fonction az ci-dessous remplace la commande : Python en mode UTF-8, \r retirés,
# et chemins de fichiers absolus traduits en chemins Windows (\\wsl.localhost\…).

_AZ_BIN=$(type -P az 2>/dev/null || true)

if [[ "$_AZ_BIN" == /mnt/* ]]; then
  _AZ_WIN_PY="$(dirname "$_AZ_BIN")/../python.exe"
  export _AZ_WIN_PY

  az() {
    local a args=()
    for a in "$@"; do
      if [[ "$a" == /* && -f "$a" ]]; then
        args+=("$(wslpath -w "$a")")
      else
        args+=("$a")
      fi
    done
    AZ_INSTALLER=MSI "$_AZ_WIN_PY" -IB -X utf8 -m azure.cli "${args[@]}" | tr -d '\r'
    return "${PIPESTATUS[0]}"
  }
  # Disponible aussi dans les scripts lancés avec « bash … » après « source scripts/env.sh ».
  export -f az
fi
unset _AZ_BIN
