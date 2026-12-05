# ulox-firma

Firma de las apps iOS de ULOX y ULOX Business. Este repositorio sólo contiene el flujo de
firma (`.github/workflows/firma-ios.yml`); no contiene código de las apps.

- El código se clona en cada ejecución del repositorio privado de ULOX con una clave de
  despliegue de sólo lectura.
- Todos los secretos (certificado y perfiles de distribución, clave de App Store Connect,
  clave de despliegue) están en el entorno `production-signing`, que exige la aprobación de un
  revisor antes de que el trabajo arranque y sólo admite la rama `main`. No hay secretos a
  nivel de repositorio.
- El registro de la compilación se cifra antes de salir de la máquina; en el registro público
  de la ejecución sólo aparecen «ok» o «fallo».
- Sólo se ejecuta a mano (`workflow_dispatch`); no hay disparadores por push ni por pull request.

Procedimiento y comprobación: `docs/FIRMA-INSTALADORES.md` y
`scripts/ci/comprobar-entorno-firma.sh` en el repositorio privado.

Ejecutor: con `-f ejecutor=alojado` (por defecto) corre en un Mac alojado por GitHub; con
`-f ejecutor=propio`, en el Mac mini de EDSITLAB (ver `ejecutor-mac/README.md`).
