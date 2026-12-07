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

## Android (desde el 07-12-2026)

Toda la firma de publicación de ULOX está aquí: también la de Android (ULOX, ULOX Business y
ULOX Vault) y el envío y la promoción en Google Play. El repositorio privado del producto ya no
tiene ningún secreto de firma (su entorno no admite revisores obligatorios con el plan de la
organización).

- `firma-android.yml`: `compilar` corre en el entorno `compilacion` (sólo la clave de despliegue de
  sólo lectura y claves públicas; ningún secreto de firma) y deja el fichero sin firmar cifrado
  para el trabajo de firma; `firmar` y, si se pide, `subir` corren en `production-signing`, que
  exige la aprobación de un revisor antes de arrancar cada trabajo y sólo admite `main`. La firma
  no instala ni ejecuta dependencias de la compilación; la subida no ve el almacén de claves.
- `play-promover.yml`: promoción de pista en Play, también en `production-signing`.
- Registros: lo que imprime la compilación y el fichero firmado salen sellados para EDSITLAB
  (artefactos `registro-compilar` y `registro-firmar`); en el registro público sólo hay
  «ok»/«fallo» y las huellas SHA-256 del fichero y del certificado (son públicas).

Ejemplo: `gh workflow run firma-android.yml -R EDSITLAB/ulox-firma -f app=ulox -f formato=aab
-f ref=v1.2.0-apps.2 -f version_name=1.2.0 -f subir=0`; el revisor aprueba el trabajo `firmar` en
la página de la ejecución (o por la API `pending_deployments`).
