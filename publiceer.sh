#!/bin/bash
# publiceer.sh - zet het SFC Security Dashboard live op GitHub Pages.
#
# Gebruik (in Terminal, in deze map):
#   ./publiceer.sh "korte omschrijving van de wijziging"
#   ./publiceer.sh --nieuw-wachtwoord      (opgeslagen wachtwoord vergeten/vervangen)
#
# Wat het doet:
#   1. pakt de onversleutelde bron (dashboard-bron.html, staat NIET in git)
#   2. versleutelt die met StatiCrypt tot index.html (zelfde salt, dus
#      "Remember me" blijft werken voor wie al ingelogd is)
#   3. commit index.html en pusht naar zowel main als site
#   4. wacht tot https://jw-jw23.github.io/SFC-Dashboard/ de nieuwe versie toont
#
# Het wachtwoord staat alleen in de macOS-sleutelhanger (Keychain), nooit in de repo.

set -euo pipefail
cd "$(dirname "$0")"

BRON="${SFC_BRON:-dashboard-bron.html}"
SITE_URL="${SFC_SITE_URL:-https://jw-jw23.github.io/SFC-Dashboard/}"
SALT="0dbcb0947501cbd9ea2e599769ece45d"
STATICRYPT="staticrypt@3.5.4"
KC_SERVICE="sfc-dashboard-staticrypt"
KC_ACCOUNT="${USER:-sfc}"
WACHT_MAX="${SFC_WACHT_MAX:-60}"         # x 10 seconden = 10 minuten wachten op GitHub Pages

rood() { printf '\033[31m%s\033[0m\n' "$*"; }
groen() { printf '\033[32m%s\033[0m\n' "$*"; }
stap() { printf '\n\033[1m%s\033[0m\n' "$*"; }
stop() { rood "STOP: $*"; exit 1; }
hash() { shasum -a 256 "$1" | cut -d' ' -f1; }

heeft_keychain() { command -v security >/dev/null 2>&1; }
wachtwoord_wissen() {
  if heeft_keychain; then
    security delete-generic-password -s "$KC_SERVICE" -a "$KC_ACCOUNT" >/dev/null 2>&1 || true
  fi
}

if [ "${1:-}" = "--nieuw-wachtwoord" ]; then
  wachtwoord_wissen
  echo "Opgeslagen wachtwoord gewist. Bij de volgende keer publiceren vraag ik het opnieuw."
  exit 0
fi

BERICHT="${1:-Dashboard update $(date '+%Y-%m-%d %H:%M')}"

# ---------------------------------------------------------------- controles
stap "1/6  Controles"
for c in git node npx curl shasum; do
  command -v "$c" >/dev/null 2>&1 || stop "'$c' ontbreekt. Zie HOE-PUBLICEREN.md, stap 1."
done
[ -f "$BRON" ] || stop "$BRON niet gevonden in $(pwd). Laat Claude de nieuwe versie hier neerzetten."
grep -q 'staticrypt' "$BRON" && stop "$BRON is al versleuteld. De bron moet de onversleutelde versie zijn."
grep -q '<title>SFC Security Dashboard' "$BRON" || stop "$BRON lijkt niet op het dashboard (titel ontbreekt)."
tail -c 200 "$BRON" | grep -qi '</html>' || stop "$BRON is niet compleet (geen </html> aan het eind)."
git check-ignore -q "$BRON" || stop "$BRON staat niet in .gitignore. Zo zou de onversleutelde versie in git kunnen komen."
echo "Bron: $BRON ($(( $(wc -c < "$BRON") / 1024 )) KB)"

# ---------------------------------------------------------------- git bijwerken
stap "2/6  Laatste versie van GitHub ophalen"
[ -z "$(git status --porcelain)" ] || { git status --short; stop "Er staan losse wijzigingen in deze map (zie hierboven)."; }
git fetch -q origin main site
git checkout -q main
git merge -q --ff-only origin/main || stop "main loopt anders dan GitHub. Vraag Claude om hulp."
if ! git merge-base --is-ancestor origin/site origin/main; then
  stop "Branch 'site' heeft wijzigingen die niet in 'main' zitten. Vraag Claude om hulp."
fi
echo "OK, op $(git log -1 --format='%h %s' | cut -c1-70)"

# ---------------------------------------------------------------- wachtwoord
stap "3/6  Wachtwoord"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PW=""
if heeft_keychain; then
  PW="$(security find-generic-password -s "$KC_SERVICE" -a "$KC_ACCOUNT" -w 2>/dev/null || true)"
fi
[ -z "$PW" ] && PW="${SFC_WACHTWOORD:-}"
NIEUW=0
if [ -z "$PW" ]; then
  printf "Wachtwoord van het dashboard (je ziet niets tijdens het typen): "
  read -rs PW; echo
  [ -n "$PW" ] || stop "Geen wachtwoord ingevuld."
  NIEUW=1
fi
export STATICRYPT_PASSWORD="$PW"

# Controleer het wachtwoord op de huidige site: anders sluit een typfout iedereen buiten.
mkdir -p "$TMP/oud"
if ! npx --yes "$STATICRYPT" index.html --decrypt -c false -s "$SALT" -d "$TMP/oud" >"$TMP/log" 2>&1 \
   || [ ! -s "$TMP/oud/index.html" ]; then
  [ "$NIEUW" = 0 ] && wachtwoord_wissen
  cat "$TMP/log" | tail -3
  stop "Dit wachtwoord opent de huidige site niet. Er is niets gepubliceerd. Probeer het opnieuw."
fi
if [ "$NIEUW" = 1 ] && heeft_keychain; then
  security add-generic-password -U -s "$KC_SERVICE" -a "$KC_ACCOUNT" -w "$PW"
  echo "Wachtwoord klopt en is bewaard in de sleutelhanger (Keychain)."
else
  echo "Wachtwoord klopt."
fi

if cmp -s "$BRON" "$TMP/oud/index.html"; then
  groen "Geen wijzigingen: de bron is precies wat er al live staat. Klaar."
  exit 0
fi

# ---------------------------------------------------------------- versleutelen
stap "4/6  Versleutelen"
mkdir -p "$TMP/in" "$TMP/uit" "$TMP/check"
cp "$BRON" "$TMP/in/index.html"
npx --yes "$STATICRYPT" "$TMP/in/index.html" -c false -d "$TMP/uit" \
  -s "$SALT" --short --remember 30 \
  --template-title "SFC Security Dashboard" \
  --template-instructions "Enter the password to open the dashboard." \
  --template-button "Open" \
  --template-placeholder "Password" \
  --template-remember "Remember me for 30 days" \
  --template-error "Incorrect password" \
  --template-toggle-show "Show password" \
  --template-toggle-hide "Hide password" \
  --template-color-primary "#6e0c2c" \
  --template-color-secondary "#f5f1ea" >"$TMP/log" 2>&1 || { cat "$TMP/log"; stop "Versleutelen mislukt."; }
# Proef: terug ontsleutelen moet exact de bron opleveren.
npx --yes "$STATICRYPT" "$TMP/uit/index.html" --decrypt -c false -s "$SALT" -d "$TMP/check" >/dev/null 2>&1 \
  && cmp -s "$BRON" "$TMP/check/index.html" || stop "Controle na versleutelen mislukt. Er is niets gepubliceerd."
grep -q 'staticrypt' "$TMP/uit/index.html" || stop "Uitvoer is niet versleuteld."
cp "$TMP/uit/index.html" index.html
echo "OK, index.html versleuteld en gecontroleerd."

# ---------------------------------------------------------------- commit en push
stap "5/6  Opslaan en naar GitHub sturen (main en site)"
git add index.html
git diff --cached --name-only | grep -qv '^index.html$' && stop "Er zou meer dan index.html meegaan. Afgebroken."
git commit -q -m "$BERICHT"
git push -q --atomic origin main:main main:site || stop "Pushen mislukt. Controleer je internet of 'gh auth status'."
VERWACHT="$(hash index.html)"
echo "OK, $(git log -1 --format='%h') staat op main en site."

# ---------------------------------------------------------------- live controleren
stap "6/6  Wachten tot de live site de nieuwe versie toont"
i=0
while [ "$i" -lt "$WACHT_MAX" ]; do
  if curl -fsSL -H 'Cache-Control: no-cache' "${SITE_URL}?v=$(date +%s)$i" -o "$TMP/live.html" 2>/dev/null \
     && [ "$(hash "$TMP/live.html")" = "$VERWACHT" ]; then
    echo
    groen "OK: de nieuwe versie staat live op $SITE_URL (even verversen in je browser)."
    exit 0
  fi
  printf '.'
  sleep 10
  i=$((i + 1))
done
echo
rood "Na 10 minuten toont de site nog de oude versie. De push is wel gelukt."
rood "Kijk op https://github.com/jw-jw23/SFC-Dashboard/actions of draai het script later nog eens."
exit 2
