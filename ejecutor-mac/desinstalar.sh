#!/bin/bash
# Deshace instalar.sh por completo, en orden inverso:  sudo bash desinstalar.sh
# Después, en GitHub: revocar el token de grano fino (Settings > Developer settings > Fine-grained
# tokens) y, si el flujo apuntaba al ejecutor propio, volver a ejecutor=alojado.
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "Lánzalo con sudo"; exit 1; }
U=runner-firma; G=runner-firma; H=/Users/runner-firma; DUENO=fernando
BASE=/usr/local/ulox-runner-firma
PLIST=/Library/LaunchDaemons/com.edsitlab.ulox-runner-firma.plist
REPO=EDSITLAB/ulox-firma
ACL="user:$U deny list,search,add_file,add_subdirectory,delete_child,readattr,readextattr,readsecurity"

echo "== 6. LaunchDaemon fuera"
launchctl bootout system "$PLIST" 2> /dev/null || true
rm -f "$PLIST"
pkill -KILL -u "$U" 2> /dev/null || true

echo "== registros de ejecutor mac-mini-firma-* en $REPO"
if [ -s "$BASE/cabecera-api" ]; then
  for id in $(curl -sS -H @"$BASE/cabecera-api" -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$REPO/actions/runners?per_page=100" |
    /usr/bin/python3 -c 'import json,sys; [print(r["id"]) for r in json.load(sys.stdin).get("runners",[]) if r["name"].startswith("mac-mini-firma")]'); do
    curl -sS -o /dev/null -w "borrado $id: HTTP %{http_code}\n" -X DELETE -H @"$BASE/cabecera-api" "https://api.github.com/repos/$REPO/actions/runners/$id"
  done
fi

echo "== 3-4. $BASE (token, plantilla, ejecutor) y registros"
rm -rf "$BASE" /Library/Logs/ulox-runner-firma

echo "== 2. ACL de /Users/$DUENO"
chmod -a "$ACL" "/Users/$DUENO" 2> /dev/null || true
ls -led "/Users/$DUENO"

echo "== 1. usuario y grupo"
dscl . -delete "/Users/$U" 2> /dev/null || true
dseditgroup -o delete "$G" 2> /dev/null || true
rm -rf "$H"
find /private/var/folders -maxdepth 2 -user 650 -exec rm -rf {} + 2> /dev/null || true
id "$U" 2> /dev/null && echo "AVISO: $U sigue existiendo" || echo "DESINSTALADO"
