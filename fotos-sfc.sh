#!/bin/zsh
# Haalt NIEUWE foto's uit het Foto's-album "SFC" op als JPEG naar ./fotos-sfc/
# Leest alleen dat ene album; de rest van de bibliotheek wordt niet aangeraakt.
# Al geëxporteerde items (op Foto's-id) worden overgeslagen; zie fotos-sfc/.geexporteerd
# Gebruik:  ./fotos-sfc.sh            (album "SFC")
#           ./fotos-sfc.sh "Andere"   (ander albumnaam, optioneel)
set -euo pipefail
ALBUM="${1:-SFC}"
DIR="$(cd "$(dirname "$0")" && pwd)/fotos-sfc"
STATE="$DIR/.geexporteerd"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$DIR"; touch "$STATE"

# 1. ids van de items in het album (zoekt ook in mappen)
IDS=$(osascript - "$ALBUM" <<'EOF'
on findAlbum(f, n)
	tell application "Photos"
		repeat with a in (albums of f)
			if name of a is n then return a
		end repeat
		repeat with sf in (folders of f)
			set r to my findAlbum(sf, n)
			if r is not missing value then return r
		end repeat
	end tell
	return missing value
end findAlbum
on run argv
	set n to item 1 of argv
	tell application "Photos"
		set alb to missing value
		repeat with a in albums
			if name of a is n then set alb to a
		end repeat
		if alb is missing value then
			repeat with f in folders
				set alb to my findAlbum(f, n)
				if alb is not missing value then exit repeat
			end repeat
		end if
		if alb is missing value then error "Album niet gevonden: " & n
		set out to ""
		repeat with m in (media items of alb)
			set out to out & (id of m) & linefeed
		end repeat
		return out
	end tell
end run
EOF
)

NEW=0
while IFS= read -r id; do
  [[ -z "$id" ]] && continue
  grep -qxF "$id" "$STATE" && continue
  rm -rf "$TMP"/*(N)
  # 2. exporteer dit ene item; Photos levert JPEG (huidige versie) en haalt het zo nodig uit iCloud
  osascript - "$id" "$TMP" <<'EOF'
on run argv
	tell application "Photos"
		set m to media item id (item 1 of argv)
		with timeout of 600 seconds
			export {m} to (POSIX file (item 2 of argv) as alias)
		end timeout
	end tell
end run
EOF
  stamp=$(osascript -e "tell application \"Photos\" to get date of media item id \"$id\"" -e 'set d to result' -e 'return (year of d as string) & "-" & text -2 thru -1 of ("0" & ((month of d) as integer)) & "-" & text -2 thru -1 of ("0" & day of d)' 2>/dev/null || date +%Y-%m-%d)
  for f in "$TMP"/*(N); do
    base="${f:t}"; ext="${base:e:l}"
    if [[ "$ext" == "heic" ]]; then sips -s format jpeg "$f" --out "${f:r}.jpg" >/dev/null && rm "$f" && f="${f:r}.jpg" && base="${f:t}"; fi
    mv -n "$f" "$DIR/${stamp}_${base}"
    echo "nieuw: ${stamp}_${base}"
  done
  echo "$id" >> "$STATE"; NEW=$((NEW+1))
done <<< "$IDS"
echo "Klaar: $NEW nieuw(e) item(s) uit album \"$ALBUM\" in $DIR"
