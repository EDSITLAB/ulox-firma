#!/bin/bash
# Supervisor del ejecutor propio de firma iOS (ULOX-CR-12) en el Mac mini.
#
# Corre como root desde /Library/LaunchDaemons/com.edsitlab.ulox-runner-firma.plist y repite:
#   1. deja el usuario runner-firma sin procesos y su carpeta personal igual que la plantilla
#      (nada de un trabajo sobrevive al siguiente: claves SSH, llaveros, perfiles, cachés);
#   2. borra los registros de ejecutor de esta máquina que hayan quedado desconectados;
#   3. pide a GitHub una configuración JIT (un solo trabajo) para EDSITLAB/ulox-firma;
#   4. arranca el ejecutor como runner-firma con esa configuración y espera a que acabe.
#
# El token de GitHub (permiso Administration del repositorio ulox-firma) sólo lo lee root:
# está en "$BASE/cabecera-api" (root, 0600) y se pasa a curl con -H @fichero, nunca en la
# línea de órdenes. runner-firma no puede leerlo ni modificar nada de "$BASE".
#
# Uso: supervisor.sh            bucle (lo que lanza launchd)
#      supervisor.sh --plantilla  rehace la plantilla de la carpeta personal y sale
set -u
umask 077

BASE=/usr/local/ulox-runner-firma
U=runner-firma
H=/Users/runner-firma
REPO=EDSITLAB/ulox-firma
PREFIJO=mac-mini-firma
ETIQUETAS='"self-hosted","macOS","ARM64","ulox-firma-ios"'
API=https://api.github.com
RUNNER_TGZ="$BASE/actions-runner-osx-arm64.tar.gz"
PLANTILLA="$BASE/plantilla-home"

log() { echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $*"; }

UIDN="$(id -u "$U" 2>/dev/null)" || { log "no existe el usuario $U"; sleep 300; exit 1; }

# launchctl asuser mete el proceso en el espacio de arranque del usuario (llaveros y simulador
# lo necesitan). Si launchd no lo admite para un usuario sin sesión, se sigue sin él.
COMO_USUARIO=(/usr/bin/sudo -u "$U" -H)
if /bin/launchctl asuser "$UIDN" /usr/bin/true 2> /dev/null; then
  COMO_USUARIO=(/bin/launchctl asuser "$UIDN" /usr/bin/sudo -u "$U" -H)
fi

ENTORNO=(/usr/bin/env -i "HOME=$H" "USER=$U" "LOGNAME=$U" SHELL=/bin/zsh LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
  "PATH=$H/herramientas/ruby/bin:$H/.gem/ruby/3.4.0/bin:$H/.cargo/bin:/usr/bin:/bin:/usr/sbin:/sbin")

api() { # api MÉTODO RUTA [cuerpo]
  local m="$1" r="$2" d="${3:-}"
  if [ -n "$d" ]; then
    /usr/bin/curl -sS --fail-with-body --max-time 60 -X "$m" -H @"$BASE/cabecera-api" \
      -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' \
      -H 'Content-Type: application/json' --data "$d" "$API$r"
  else
    /usr/bin/curl -sS --fail-with-body --max-time 60 -X "$m" -H @"$BASE/cabecera-api" \
      -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' "$API$r"
  fi
}

parar_procesos() {
  /usr/bin/pkill -TERM -u "$UIDN" 2> /dev/null; sleep 3
  /usr/bin/pkill -KILL -u "$UIDN" 2> /dev/null; sleep 1
  # Simuladores que el trabajo haya dejado (CoreSimulator corre como el usuario).
  /usr/bin/pkill -KILL -u "$UIDN" 2> /dev/null || true
}

limpiar_temporales() {
  /usr/bin/find /private/tmp /private/var/tmp -mindepth 1 -user "$UIDN" -delete 2> /dev/null || true
  local d
  for d in /private/var/folders/*/*; do
    [ "$(/usr/bin/stat -f %u "$d" 2> /dev/null)" = "$UIDN" ] || continue
    /bin/rm -rf "$d"/T/* "$d"/C/* 2> /dev/null || true
  done
}

restaurar_home() {
  [ -d "$PLANTILLA" ] || { log "falta la plantilla $PLANTILLA"; return 1; }
  parar_procesos
  limpiar_temporales
  /usr/bin/rsync -a --delete "$PLANTILLA/" "$H/" || return 1
  /usr/sbin/chown "$U:$U" "$H" && /bin/chmod 700 "$H"
}

borrar_desconectados() {
  local lista id
  lista="$(api GET "/repos/$REPO/actions/runners?per_page=100")" || return 0
  for id in $(printf '%s' "$lista" | /usr/bin/python3 -c '
import json, sys
for r in json.load(sys.stdin).get("runners", []):
    if r["name"].startswith(sys.argv[1]) and r["status"] == "offline" and not r.get("busy"):
        print(r["id"])' "$PREFIJO" 2> /dev/null); do
    api DELETE "/repos/$REPO/actions/runners/$id" > /dev/null && log "borrado registro desconectado $id"
  done
}

preparar_runner() {
  /bin/rm -rf "$H/runner" && /bin/mkdir -p "$H/runner" || return 1
  /usr/bin/tar -xzf "$RUNNER_TGZ" -C "$H/runner" || return 1
  # Gancho de inicio de trabajo (root, sólo lectura para runner-firma): rechaza todo lo que no
  # sea firma-ios.yml lanzado a mano desde main de EDSITLAB/ulox-firma por un actor permitido.
  printf '%s\n' "ACTIONS_RUNNER_HOOK_JOB_STARTED=$BASE/gancho-inicio.sh" "LANG=en_US.UTF-8" "LC_ALL=en_US.UTF-8" > "$H/runner/.env"
  printf '%s\n' "$H/herramientas/ruby/bin:$H/.gem/ruby/3.4.0/bin:$H/.cargo/bin:/usr/bin:/bin:/usr/sbin:/sbin" > "$H/runner/.path"
  /usr/sbin/chown -R "$U:$U" "$H/runner"
}

hacer_plantilla() {
  log "plantilla: carpeta personal limpia y aprovisionamiento como $U"
  parar_procesos
  limpiar_temporales
  /bin/rm -rf "$H" && /usr/sbin/createhomedir -c -u "$U" > /dev/null || return 1
  /usr/sbin/chown "$U:$U" "$H" && /bin/chmod 700 "$H"
  /bin/cp "$BASE/aprovisionar.sh" "$H/aprovisionar.sh" && /usr/sbin/chown "$U:$U" "$H/aprovisionar.sh"
  (cd "$H" && "${COMO_USUARIO[@]}" "${ENTORNO[@]}" /bin/bash "$H/aprovisionar.sh") || { log "plantilla: aprovisionamiento FALLÓ"; return 1; }
  /bin/rm -f "$H/aprovisionar.sh"
  parar_procesos
  /bin/rm -rf "$PLANTILLA.nueva" && /bin/mkdir -m 700 "$PLANTILLA.nueva" || return 1
  /usr/bin/rsync -a "$H/" "$PLANTILLA.nueva/" || return 1
  /bin/rm -rf "$PLANTILLA" && /bin/mv "$PLANTILLA.nueva" "$PLANTILLA" && /bin/chmod 700 "$PLANTILLA"
  log "plantilla: lista ($(/usr/bin/du -sh "$PLANTILLA" | /usr/bin/cut -f1))"
}

if [ "${1:-}" = --plantilla ]; then hacer_plantilla; exit $?; fi

[ -d "$PLANTILLA" ] || hacer_plantilla || { sleep 300; exit 1; }

espera=30
while :; do
  if ! restaurar_home; then log "no se pudo restaurar la carpeta personal"; sleep 300; continue; fi
  borrar_desconectados
  nombre="$PREFIJO-$(date -u +%Y%m%d%H%M%S)"
  respuesta="$(api POST "/repos/$REPO/actions/runners/generate-jitconfig" \
    "{\"name\":\"$nombre\",\"runner_group_id\":1,\"labels\":[$ETIQUETAS],\"work_folder\":\"_work\"}")"
  jit="$(printf '%s' "$respuesta" | /usr/bin/plutil -extract encoded_jit_config raw -o - - 2> /dev/null)"
  if [ -z "$jit" ]; then
    log "no se obtuvo configuración JIT (reintento en ${espera}s): $(printf '%s' "$respuesta" | /usr/bin/head -c 300)"
    sleep "$espera"; [ "$espera" -lt 900 ] && espera=$((espera * 2)); continue
  fi
  espera=30
  preparar_runner || { log "no se pudo preparar el ejecutor"; sleep 60; continue; }
  log "ejecutor $nombre a la espera de un trabajo"
  (cd "$H/runner" && "${COMO_USUARIO[@]}" "${ENTORNO[@]}" ./run.sh --jitconfig "$jit")
  rc=$?
  unset jit respuesta
  log "ejecutor $nombre terminó (rc=$rc)"
  sleep 5
done
