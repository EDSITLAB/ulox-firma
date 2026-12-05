#!/bin/bash
# Aprovisiona la carpeta personal de runner-firma con lo que ios-tienda.sh necesita y el Mac no
# trae (los Mac alojados de GitHub sí): Ruby moderno + CocoaPods y Rust con los destinos iOS.
# Lo lanza supervisor.sh --plantilla como runner-firma; el resultado se copia a la plantilla
# que se restaura antes de cada trabajo. Todo se descarga con su suma SHA-256 fijada.
set -euo pipefail
cd "$HOME"

RUBY_URL=https://github.com/Homebrew/homebrew-portable-ruby/releases/download/3.4.5/portable-ruby-3.4.5.arm64_big_sur.bottle.tar.gz
RUBY_SHA=20fa657858e44a4b39171d6e4111f8a9716eb62a78ebbd1491d94f90bb7b830a
COCOAPODS=1.17.0
RUSTUP_URL=https://static.rust-lang.org/rustup/dist/aarch64-apple-darwin/rustup-init

d="$(mktemp -d)"
trap 'rm -rf "$d"' EXIT

echo "== Ruby portátil (Homebrew) 3.4.5"
curl -sSfL -o "$d/ruby.tgz" "$RUBY_URL"
echo "$RUBY_SHA  $d/ruby.tgz" | shasum -a 256 -c -
mkdir -p "$d/ruby" herramientas
tar -xzf "$d/ruby.tgz" -C "$d/ruby"
rm -rf herramientas/ruby && mv "$d/ruby/portable-ruby/3.4.5" herramientas/ruby
ruby -v
ruby -ropenssl -ryaml -e 'puts OpenSSL::OPENSSL_VERSION'

echo "== CocoaPods $COCOAPODS (gemas del usuario)"
# Con ~/.gem presente RubyGems usa ~/.gem/ruby/3.4.0 (si no, ~/.local/share/gem); el PATH del
# supervisor apunta a ~/.gem/ruby/3.4.0/bin.
mkdir -p "$HOME/.gem"
[ "$(ruby -e 'print Gem.user_dir')" = "$HOME/.gem/ruby/3.4.0" ] || { echo "Gem.user_dir inesperado: $(ruby -e 'print Gem.user_dir')"; exit 1; }
gem install cocoapods -v "$COCOAPODS" --user-install --no-document > "$d/gem.log" 2>&1 || { tail -n 40 "$d/gem.log"; exit 1; }
pod --version

echo "== rustup (suma publicada por rust-lang) y destinos iOS"
curl -sSfL -o "$d/rustup-init" "$RUSTUP_URL"
esperado="$(curl -sSfL "$RUSTUP_URL.sha256" | awk '{print $1}')"
echo "$esperado  $d/rustup-init" | shasum -a 256 -c -
chmod +x "$d/rustup-init"
"$d/rustup-init" -y --no-modify-path --profile minimal --default-toolchain stable > "$d/rustup.log" 2>&1 || { tail -n 40 "$d/rustup.log"; exit 1; }
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
cargo --version

echo "== Xcode y simuladores (crea el juego de dispositivos por defecto del usuario)"
xcodebuild -version
xcrun simctl list runtimes
xcrun simctl list devices available | head -n 20
echo "== aprovisionamiento OK"
