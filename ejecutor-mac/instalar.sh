#!/bin/bash
# Instala el ejecutor propio de firma iOS (ULOX-CR-12) en el Mac mini. Se lanza UNA vez con sudo:
#   sudo bash instalar.sh            (pide el token de grano fino sin mostrarlo)
#   sudo bash instalar.sh --token    (sustituye el token guardado)
# Qué hace (y desinstalar.sh deshace, en orden inverso):
#   1. grupo y usuario oculto runner-firma (UID/GID 650, sin administrador, contraseña aleatoria
#      que nadie conoce, sin acceso por SSH);
#   2. ACL que impide a runner-firma entrar en /Users/fernando (llaveros de Developer ID, ~/certs);
#   3. /usr/local/ulox-runner-firma (root): supervisor, gancho de inicio, aprovisionamiento,
#      actores permitidos, ejecutor de GitHub verificado por SHA-256 y el token (root, 0600);
#   4. plantilla de la carpeta personal de runner-firma (Ruby + CocoaPods + Rust iOS);
#   5. comprobaciones de aislamiento;
#   6. LaunchDaemon com.edsitlab.ulox-runner-firma (sobrevive a reinicios, sin sesión iniciada).
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Lánzalo con sudo"; exit 1; }
AQUI="$(cd "$(dirname "$0")" && pwd)"
U=runner-firma; G=runner-firma; ID=650; H=/Users/runner-firma
DUENO=fernando
BASE=/usr/local/ulox-runner-firma
PLIST=/Library/LaunchDaemons/com.edsitlab.ulox-runner-firma.plist
REPO=EDSITLAB/ulox-firma
RUNNER_VER=2.338.2
RUNNER_SHA=25a065af409ffa317ab4d5a3b614dd15fc9c40f2172bc1b35a1b1258e919a388
ACL="user:$U deny list,search,add_file,add_subdirectory,delete_child,readattr,readextattr,readsecurity"
paso() { echo; echo "== $*"; }

paso "1. grupo y usuario $U"
if ! dscl . -read "/Groups/$G" > /dev/null 2>&1; then
  dscl . -list /Groups PrimaryGroupID | awk -v i="$ID" '$2==i{f=1} END{exit f}' || { echo "GID $ID ocupado"; exit 1; }
  dseditgroup -o create -i "$ID" -r "Ejecutor firma ULOX" "$G"
fi
if ! dscl . -read "/Users/$U" > /dev/null 2>&1; then
  dscl . -list /Users UniqueID | awk -v i="$ID" '$2==i{f=1} END{exit f}' || { echo "UID $ID ocupado"; exit 1; }
  dscl . -create "/Users/$U"
  dscl . -create "/Users/$U" UniqueID "$ID"
  dscl . -create "/Users/$U" PrimaryGroupID "$ID"
  dscl . -create "/Users/$U" UserShell /bin/zsh
  dscl . -create "/Users/$U" RealName "Ejecutor firma ULOX (CR-12)"
  dscl . -create "/Users/$U" NFSHomeDirectory "$H"
  dscl . -create "/Users/$U" IsHidden 1
  dscl . -passwd "/Users/$U" "$(openssl rand -base64 36)"
fi
[ -d "$H" ] || createhomedir -c -u "$U" > /dev/null
chown "$U:$G" "$H"; chmod 700 "$H"
for g in admin _developer com.apple.access_ssh com.apple.access_screensharing; do
  if dsmemberutil checkmembership -U "$U" -G "$g" | grep -q 'is a member'; then echo "ERROR: $U es miembro de $g"; exit 1; fi
done
id "$U"

paso "2. ACL: $U no entra en /Users/$DUENO"
ls -led "/Users/$DUENO" | grep -qF "user:$U deny" || chmod +a "$ACL" "/Users/$DUENO"
ls -led "/Users/$DUENO"

paso "3. $BASE"
install -d -o root -g wheel -m 755 "$BASE"
for f in supervisor.sh gancho-inicio.sh aprovisionar.sh; do install -o root -g wheel -m 755 "$AQUI/$f" "$BASE/$f"; done
[ -f "$BASE/actores-permitidos" ] || printf '%s\n' faseds > "$BASE/actores-permitidos"
chown root:wheel "$BASE/actores-permitidos"; chmod 644 "$BASE/actores-permitidos"
t="$(mktemp -d)"
curl -sSfL -o "$t/r.tgz" "https://github.com/actions/runner/releases/download/v$RUNNER_VER/actions-runner-osx-arm64-$RUNNER_VER.tar.gz"
echo "$RUNNER_SHA  $t/r.tgz" | shasum -a 256 -c -
install -o root -g wheel -m 644 "$t/r.tgz" "$BASE/actions-runner-osx-arm64.tar.gz"
rm -rf "$t"
if [ ! -s "$BASE/cabecera-api" ] || [ "${1:-}" = --token ]; then
  echo "Pega el token de grano fino (EDSITLAB, sólo ulox-firma, Administration: Read and write). No se muestra:"
  IFS= read -rs TOKEN; echo
  [ -n "$TOKEN" ] || { echo "token vacío"; exit 1; }
  ( umask 077; printf 'Authorization: Bearer %s\n' "$TOKEN" > "$BASE/cabecera-api.nueva" )
  unset TOKEN
  codigo="$(curl -sS -o /dev/null -w '%{http_code}' -H @"$BASE/cabecera-api.nueva" -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$REPO/actions/runners")"
  [ "$codigo" = 200 ] || { rm -f "$BASE/cabecera-api.nueva"; echo "el token no sirve para $REPO (HTTP $codigo)"; exit 1; }
  mv "$BASE/cabecera-api.nueva" "$BASE/cabecera-api"
fi
chown root:wheel "$BASE/cabecera-api"; chmod 600 "$BASE/cabecera-api"
install -d -o root -g admin -m 750 /Library/Logs/ulox-runner-firma
ls -la "$BASE"

paso "4. plantilla de la carpeta personal (tarda: descarga Ruby, CocoaPods y Rust)"
bash "$BASE/supervisor.sh" --plantilla

paso "5. comprobaciones de aislamiento (todas deben decir «bloqueado»)"
fallos=0
como() { sudo -u "$U" -H "$@" > /dev/null 2>&1; }
for p in "/Users/$DUENO" "/Users/$DUENO/certs" "/Users/$DUENO/Library/Keychains/firma-ulox.keychain-db" "$BASE/cabecera-api"; do
  if como /bin/ls "$p" || como /bin/cat "$p"; then echo "LEGIBLE (mal): $p"; fallos=1; else echo "bloqueado: $p"; fi
done
for p in "$BASE/supervisor.sh" "$BASE/gancho-inicio.sh" "$BASE/actores-permitidos" "$BASE/plantilla-home"; do
  if como /usr/bin/touch "$p"; then echo "ESCRIBIBLE (mal): $p"; fallos=1; else echo "bloqueado (escritura): $p"; fi
done
if como /usr/bin/sudo -n true; then echo "sudo SIN contraseña (mal)"; fallos=1; else echo "bloqueado: sudo"; fi
[ "$fallos" = 0 ] || { echo "ERROR: el aislamiento no es el esperado; no se arranca el servicio"; exit 1; }

paso "6. LaunchDaemon"
install -o root -g wheel -m 644 "$AQUI/com.edsitlab.ulox-runner-firma.plist" "$PLIST"
launchctl bootout system "$PLIST" 2> /dev/null || true
launchctl bootstrap system "$PLIST"
launchctl print system/com.edsitlab.ulox-runner-firma | grep -E 'state|pid' | head -3
for _ in $(seq 1 24); do
  sleep 5
  if curl -sS -H @"$BASE/cabecera-api" -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$REPO/actions/runners" |
    /usr/bin/python3 -c 'import json,sys; sys.exit(0 if any(r["name"].startswith("mac-mini-firma") and r["status"]=="online" for r in json.load(sys.stdin)["runners"]) else 1)'; then
    echo "INSTALACIÓN OK: ejecutor mac-mini-firma en línea en $REPO"; exit 0
  fi
done
echo "El servicio está cargado pero el ejecutor aún no sale en línea; mira /Library/Logs/ulox-runner-firma/supervisor.log"
exit 1
