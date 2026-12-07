# Promueve a otra pista de Google Play un versionCode YA registrado (ULOX-CR-12). Lo ejecuta
# play-promover.yml en el entorno production-signing (aprobación obligatoria de un revisor).
# Credenciales en $SA_JSON (nunca se escriben en disco ni se imprimen).
import json
import os

from google.oauth2 import service_account
from googleapiclient.discovery import build

PAQUETES = {"ulox": "com.edsitlab.ulox", "business": "com.edsitlab.ulox.business"}
PKG = PAQUETES[os.environ["APP"]]
code = int(os.environ["VERSION_CODE"])
track = os.environ["PLAY_TRACK"]
name = os.environ.get("RELEASE_NAME") or None

creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ["SA_JSON"]),
    scopes=["https://www.googleapis.com/auth/androidpublisher"])
svc = build("androidpublisher", "v3", credentials=creds, cache_discovery=False)

eid = svc.edits().insert(packageName=PKG, body={}).execute()["id"]
bundles = svc.edits().bundles().list(packageName=PKG, editId=eid).execute()
codes = [b["versionCode"] for b in bundles.get("bundles", [])]
if code not in codes:
    raise SystemExit(f"el versionCode {code} no está registrado en Play")
release = {"versionCodes": [str(code)], "status": "completed"}
if name:
    release["name"] = name
svc.edits().tracks().update(packageName=PKG, editId=eid, track=track,
                            body={"track": track, "releases": [release]}).execute()
svc.edits().commit(packageName=PKG, editId=eid).execute()
print(f"pista {track} -> versionCode {code}: COMMIT OK")
