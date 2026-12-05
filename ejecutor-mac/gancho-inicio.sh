#!/bin/bash
# Gancho de inicio de trabajo del ejecutor propio (ACTIONS_RUNNER_HOOK_JOB_STARTED).
# Corre antes del primer paso; si sale con error, el trabajo falla sin ejecutar nada.
# Defensa en profundidad para un repositorio público: aunque alguien aprobara por error un
# pull request de un fork que apuntara a estas etiquetas, este ejecutor no lo correría.
# Root es el dueño de este fichero y de actores-permitidos; runner-firma sólo los lee.
set -u
BASE=/usr/local/ulox-runner-firma
rechazar() { echo "ejecutor propio: trabajo RECHAZADO ($1)"; exit 1; }

[ "${GITHUB_REPOSITORY:-}" = EDSITLAB/ulox-firma ] || rechazar "repositorio ${GITHUB_REPOSITORY:-?}"
[ "${GITHUB_EVENT_NAME:-}" = workflow_dispatch ] || rechazar "evento ${GITHUB_EVENT_NAME:-?}"
[ "${GITHUB_REF:-}" = refs/heads/main ] || rechazar "rama ${GITHUB_REF:-?}"
[ "${GITHUB_WORKFLOW_REF:-}" = EDSITLAB/ulox-firma/.github/workflows/firma-ios.yml@refs/heads/main ] ||
  rechazar "flujo ${GITHUB_WORKFLOW_REF:-?}"
[ -n "${GITHUB_ACTOR:-}" ] && /usr/bin/grep -qxF "$GITHUB_ACTOR" "$BASE/actores-permitidos" ||
  rechazar "actor ${GITHUB_ACTOR:-?}"
if [ -n "${GITHUB_TRIGGERING_ACTOR:-}" ]; then
  /usr/bin/grep -qxF "$GITHUB_TRIGGERING_ACTOR" "$BASE/actores-permitidos" || rechazar "actor que relanza $GITHUB_TRIGGERING_ACTOR"
fi
echo "ejecutor propio: trabajo admitido"
