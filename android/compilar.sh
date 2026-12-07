#!/bin/bash
# Compila SIN FIRMAR una app Android de ULOX dentro del árbol del repositorio privado (clonado por
# el job «compilar» de firma-android.yml en la carpeta actual). ULOX-CR-12: este paso no ve ningún
# secreto de firma; deja en $SALIDA el fichero sin firmar y lo que el job de firma y el de subida
# necesitan del repositorio (notas de Play, guion de subida, huella fijada del Vault), para que esos
# jobs no tengan que clonar nada.
#
# Mismos pasos y guardas que los flujos del repositorio del producto (android-aab-play*.yml,
# android-release-apk*.yml, android-vault.yml), en el runner alojado de GitHub.
# Entradas (entorno): APP (ulox|business|vault), FORMATO (aab|apk), VERSION_CODE, VERSION_NAME,
# SUBIR (0|1), SALIDA (carpeta nueva).
set -euo pipefail
: "${APP:?}" "${FORMATO:?}" "${VERSION_CODE:?}" "${VERSION_NAME:?}" "${SUBIR:?}" "${SALIDA:?}"
mkdir -p "$SALIDA"
SDK="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
SDKM="$SDK/cmdline-tools/latest/bin/sdkmanager"
echo "app=$APP formato=$FORMATO versionCode=$VERSION_CODE versionName=$VERSION_NAME subir=$SUBIR"
echo "sha=$(git rev-parse HEAD)"

if [ "$APP" = vault ]; then
  [ "$FORMATO" = apk ] || { echo "el Vault sólo se publica como APK"; exit 64; }
  export JAVA_HOME="$JAVA_17"
  export PATH="$JAVA_HOME/bin:$PATH"
  for p in "platforms;android-34" "build-tools;34.0.0"; do
    d="$SDK/${p//;//}"; [ -d "$d" ] || { yes || true; } | "$SDKM" "$p" > /dev/null
  done
  cd android-vault
  if [ ! -x ./gradlew ]; then
    # Gradle 8.7 fijado por SHA-256 (distribución oficial).
    G="$RUNNER_TEMP/gradle-8.7-bin.zip"
    curl -fsSL -o "$G" https://services.gradle.org/distributions/gradle-8.7-bin.zip
    echo "544c35d6bd849ae8a5ed0bcea39ba677dc40f49df7d1835561582da2009b961d  $G" | sha256sum -c -
    unzip -q -o "$G" -d "$RUNNER_TEMP"
    "$RUNNER_TEMP/gradle-8.7/bin/gradle" wrapper --gradle-version 8.7 --no-daemon
    chmod +x gradlew
  fi
  # CR-54: las pruebas del autorrelleno van antes de compilar.
  ./gradlew testDebugUnitTest assembleRelease --no-daemon
  APK=app/build/outputs/apk/release/app-release-unsigned.apk
  AAPT="$(ls -d "$SDK"/build-tools/*/aapt2 | sort -V | tail -n 1)"
  MANIFIESTO="$("$AAPT" dump xmltree --file AndroidManifest.xml "$APK")"
  if grep -q 'android:debuggable.*=0xffffffff\|android:debuggable.*=true' <<< "$MANIFIESTO"; then
    echo "la variante release sale depurable (CR-25)"; exit 1
  fi
  cp "$APK" "$SALIDA/sin-firmar.apk"
  cd ..
  cp landing/public/android/ulox-vault.cert-sha256 "$SALIDA/huella-fijada.txt"
  echo "fichero=sin-firmar.apk" > "$SALIDA/meta.txt"
  exit 0
fi

case "$APP" in
  ulox) MOVIL=mobile; PRODUCTO=ulox-movil; NOTAS="distribution/play/notas-$VERSION_NAME-es.txt" ;;
  business) MOVIL=mobile-business; PRODUCTO=ulox-business-movil; NOTAS="distribution/business/play/notas-$VERSION_NAME-es.txt" ;;
  *) echo "app desconocida: $APP"; exit 64 ;;
esac
export JAVA_HOME="$JAVA_21"
export PATH="$JAVA_HOME/bin:$PATH"

# BUG-025 (sólo ULOX): sin servicio en primer plano de tipo microphone, Android 14+ silencia la llamada.
if [ "$APP" = ulox ]; then bash scripts/android_fgs_mic_guard.sh; fi

# Rust con los tres destinos Android y cargo-ndk fijado (crates.io verifica la suma).
rustup toolchain install stable --profile minimal --no-self-update
rustup target add --toolchain stable aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
cargo +stable install cargo-ndk --locked --version 4.1.2

# NDK r28 fijado (alinea las .so a páginas de 16 kB, requisito de Play).
NDK_DIR="$SDK/ndk/28.0.13004108"
[ -d "$NDK_DIR" ] || { yes || true; } | "$SDKM" "ndk;28.0.13004108" > /dev/null
export ANDROID_NDK_HOME="$NDK_DIR" ANDROID_NDK_ROOT="$NDK_DIR"
export CARGO_TARGET_DIR="$PWD/cargo-target"

(cd desktop/connector && RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384" \
  cargo +stable ndk -t arm64-v8a -t armeabi-v7a -t x86_64 \
    -o "../../$MOVIL/android/app/src/main/jniLibs" build --release --lib --locked)
find "$MOVIL/android/app/src/main/jniLibs" -name 'libulox_connector.so' -print
bash scripts/android_soname_fix.sh "$MOVIL/android/app/src/main/jniLibs"

# E-TIENDA: la web va dentro del binario (variante de tienda).
(cd frontend && npm ci)
node scripts/e-tienda/web-de-tienda.mjs --producto "$PRODUCTO"
node scripts/e-tienda/fijados.mjs check
(cd "$MOVIL" && npm ci && npx cap sync android)
node scripts/e-tienda/guardia-app.mjs --app "$MOVIL" --plataforma android
node scripts/e-tienda/guardia-crate.mjs
# Sólo si se va a subir: con la raíz marcador falla a propósito y no se firma ni se sube nada.
if [ "$SUBIR" = 1 ]; then
  node scripts/e-tienda/fijados.mjs check --publicar
  [ -f "$NOTAS" ] || { echo "faltan las notas de Play $NOTAS"; exit 1; }
fi

cd "$MOVIL/android"
chmod +x ./gradlew
if [ "$FORMATO" = aab ]; then
  ANDROID_VERSION_CODE="$VERSION_CODE" ANDROID_VERSION_NAME="$VERSION_NAME" ./gradlew bundleRelease --stacktrace
  cp app/build/outputs/bundle/release/app-release.aab "$SALIDA/sin-firmar.aab"
  echo "fichero=sin-firmar.aab" > "$SALIDA/meta.txt"
else
  ANDROID_VERSION_CODE="$VERSION_CODE" ANDROID_VERSION_NAME="$VERSION_NAME" ./gradlew assembleRelease --stacktrace
  cp app/build/outputs/apk/release/app-release-unsigned.apk "$SALIDA/sin-firmar.apk"
  echo "fichero=sin-firmar.apk" > "$SALIDA/meta.txt"
fi
cd ../..
if [ "$SUBIR" = 1 ]; then
  cp scripts/play/subir-play.mjs "$SALIDA/subir-play.mjs"
  cp "$NOTAS" "$SALIDA/notas-es.txt"
fi
