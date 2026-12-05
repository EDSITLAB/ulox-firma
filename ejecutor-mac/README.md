# Ejecutor propio de firma iOS (Mac mini de EDSITLAB)

`firma-ios.yml` con `ejecutor=propio` corre en el Mac mini de EDSITLAB en lugar de un Mac
alojado por GitHub. Este repositorio es público, así que el ejecutor está montado para que un
trabajo ajeno no pueda correr en la máquina y para que nada de un trabajo sobreviva al siguiente.

| Control | Cómo |
|---|---|
| Sin trabajos ajenos | Sólo `workflow_dispatch`; los pull request de forks exigen aprobación (todos los externos); el entorno `production-signing` exige revisor y rama `main`; y `gancho-inicio.sh` (root, sólo lectura) rechaza en el propio Mac todo lo que no sea `firma-ios.yml` lanzado a mano desde `main` por un actor de `actores-permitidos`. |
| Un trabajo por registro | El supervisor pide a GitHub una configuración JIT (efímera, un solo trabajo) para cada trabajo; los registros desconectados se borran. |
| Usuario aislado | `runner-firma` (UID/GID 650): oculto, sin administrador, sin SSH, sin sudo, contraseña aleatoria que nadie conoce; una ACL le impide entrar en `/Users/fernando` (llaveros de Developer ID, `~/certs`). |
| Nada persiste | Antes de cada trabajo se matan sus procesos, se vacían sus temporales y su carpeta personal se restaura desde una plantilla de root (`rsync --delete`): claves SSH, llaveros, perfiles y cachés del trabajo anterior desaparecen. |
| Token fuera de su alcance | El token de grano fino (sólo `ulox-firma`, Administration) está en `/usr/local/ulox-runner-firma/cabecera-api` (root, 0600) y se pasa a curl con `-H @fichero`. |
| Descargas verificadas | Ejecutor de GitHub y Ruby portátil con SHA-256 fijado; rustup con la suma publicada por rust-lang. |

Ficheros: `instalar.sh` / `desinstalar.sh` (con sudo, una vez), `supervisor.sh` (LaunchDaemon
`com.edsitlab.ulox-runner-firma`), `aprovisionar.sh` (Ruby 3.4 + CocoaPods + Rust iOS en la
plantilla), `gancho-inicio.sh`.

Operación: registro en `/Library/Logs/ulox-runner-firma/supervisor.log`; rehacer la plantilla
(nuevas versiones de herramientas): `sudo bash /usr/local/ulox-runner-firma/supervisor.sh --plantilla`
con el servicio parado; cambiar el token: `sudo bash instalar.sh --token`.
