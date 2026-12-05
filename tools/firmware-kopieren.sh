#!/usr/bin/env bash
# Copies the ESP32 firmware for the flasher pages (de/flashen.html, en/flash.html)
# from the main project into firmware/ and writes the version into the ESP Launchpad
# configuration (firmware/launchpad.toml) and onto both flasher pages, together with
# a table of size and SHA-256 checksum for each of the four files.
#
# Usage: tools/firmware-kopieren.sh [path to the zeichenroboter repo]
# Build first:  cd ~/projects/zeichenroboter/firmware && pio run -e esp32
set -euo pipefail

SRC="${1:-$HOME/projects/zeichenroboter}"
SITE="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$SRC/firmware/.pio/build/esp32"
BOOT_APP0="${BOOT_APP0:-${PLATFORMIO_CORE_DIR:-$HOME/.platformio}/packages/framework-arduinoespressif32/tools/partitions/boot_app0.bin}"
CONFIG="$SRC/firmware/src/config.h"

for f in "$BUILD/bootloader.bin" "$BUILD/partitions.bin" "$BUILD/firmware.bin" "$BOOT_APP0" "$CONFIG"; do
  [ -f "$f" ] || { echo "Fehlt: $f (erst 'pio run -e esp32' im Hauptprojekt; boot_app0.bin anderswo: BOOT_APP0=<Pfad>)" >&2; exit 1; }
done

VERSION="$(sed -n 's/^#define FIRMWARE_VERSION "\(.*\)"/\1/p' "$CONFIG")"
[ -n "$VERSION" ] || { echo "FIRMWARE_VERSION nicht gefunden in $CONFIG" >&2; exit 1; }
grep -qaF "$VERSION" "$BUILD/firmware.bin" || { echo "firmware.bin enthält $VERSION nicht – bitte neu bauen" >&2; exit 1; }

TOML="$SITE/firmware/launchpad.toml"
[ -f "$TOML" ] || { echo "Fehlt: $TOML" >&2; exit 1; }

mkdir -p "$SITE/firmware"
cp "$BUILD/bootloader.bin" "$BUILD/partitions.bin" "$BUILD/firmware.bin" "$SITE/firmware/"
cp "$BOOT_APP0" "$SITE/firmware/"

# The app name "PlotBot <version>" appears twice: in supported_apps and as the table header.
sed -i "s/\"PlotBot [^\"]*\"/\"PlotBot $VERSION\"/g" "$TOML"
[ "$(grep -c "\"PlotBot $VERSION\"" "$TOML")" = 2 ] || { echo "launchpad.toml: App-Name \"PlotBot $VERSION\" nicht an beiden Stellen" >&2; exit 1; }
for page in "$SITE/de/flashen.html" "$SITE/en/flash.html"; do
  sed -i "s|<span class=\"firmware-version\">[^<]*</span>|<span class=\"firmware-version\">$VERSION</span>|g" "$page"
done

# Checksum table on both flasher pages: replaces everything between the markers
# <!-- pruefsummen:anfang --> and <!-- pruefsummen:ende -->. Order and addresses as in launchpad.toml.
PARTS="bootloader.bin:0x1000 partitions.bin:0x8000 boot_app0.bin:0xe000 firmware.bin:0x10000"
checksum_block() { # $1 = de|en
  local lang="$1" part file addr size sum
  if [ "$lang" = de ]; then
    printf '<h2>Mit den Prüfsummen erkennen Sie veränderte Dateien</h2>\n'
    printf '<p>Das Launchpad spielt diese vier Dateien der Firmware %s auf. Wer sie selbst herunterlädt, etwa für das Aufspielen über die Konsole, kann sie mit den Prüfsummen vergleichen: unter Linux mit <code>sha256sum firmware.bin</code>, unter macOS mit <code>shasum -a 256 firmware.bin</code> und unter Windows mit <code>certutil -hashfile firmware.bin SHA256</code>.</p>\n' "$VERSION"
    printf '<table class="specs checksums">\n<thead><tr><th>Datei</th><th>Adresse</th><th>Größe (Bytes)</th><th>SHA-256</th></tr></thead>\n<tbody>\n'
  else
    printf '<h2>Checksums show whether a file has changed</h2>\n'
    printf '<p>Launchpad flashes these four files of firmware %s. If you download them yourself, for example to flash from the command line, compare them with the checksums: run <code>sha256sum firmware.bin</code> on Linux, <code>shasum -a 256 firmware.bin</code> on macOS, or <code>certutil -hashfile firmware.bin SHA256</code> on Windows.</p>\n' "$VERSION"
    printf '<table class="specs checksums">\n<thead><tr><th>File</th><th>Address</th><th>Size (bytes)</th><th>SHA-256</th></tr></thead>\n<tbody>\n'
  fi
  for part in $PARTS; do
    file="${part%%:*}"; addr="${part##*:}"
    size="$(stat -c %s "$SITE/firmware/$file")"
    sum="$(sha256sum "$SITE/firmware/$file" | cut -d' ' -f1)"
    printf '<tr><td><a href="../firmware/%s"><code>%s</code></a></td><td><code>%s</code></td><td>%s</td><td><code>%s</code></td></tr>\n' "$file" "$file" "$addr" "$size" "$sum"
  done
  printf '</tbody>\n</table>\n'
}
for lp in de:de/flashen.html en:en/flash.html; do
  page="$SITE/${lp#*:}"
  grep -qF '<!-- pruefsummen:anfang -->' "$page" && grep -qF '<!-- pruefsummen:ende -->' "$page" \
    || { echo "$page: Markierungen pruefsummen:anfang/ende fehlen" >&2; exit 1; }
  BLOCK="$(checksum_block "${lp%%:*}")" perl -0pi -e 's/(<!-- pruefsummen:anfang -->\n).*?(<!-- pruefsummen:ende -->)/$1$ENV{BLOCK}\n$2/s' "$page"
done

echo "Firmware $VERSION kopiert:"
ls -l "$SITE/firmware/"*.bin
