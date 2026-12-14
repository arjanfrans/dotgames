#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(realpath "$(dirname "$0")")"
SITE_DIR="$REPO_DIR/docs"

OPENRCT2_BIN="$HOME/.local/share/OpenRCT2/bin/openrct2"
OPENTTD_BIN="$HOME/.local/opt/openttd/openttd"
OPENTTD_USER_DIR="$HOME/.local/share/openttd"

slugify() {
    echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-|-$//g'
}

html_escape() {
    sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g' <<< "$1"
}

game_of() {
    case "$1" in
        */openrct2/saves/*) echo openrct2 ;;
        */openttd/saves/*) echo openttd ;;
    esac
}

save_name() {
    local base
    base="$(basename "$1")"
    echo "${base%.*}"
}

list_saves() {
    find "$REPO_DIR/openrct2/saves" -maxdepth 1 -type f \( -name '*.park' -o -name '*.sv6' \) 2>/dev/null
    find "$REPO_DIR/openttd/saves" -maxdepth 1 -type f -name '*.sav' 2>/dev/null
}

render_openrct2() {
    local save="$1" out="$2" tmp
    tmp="$(mktemp -d)"
    "$OPENRCT2_BIN" screenshot "$save" "$tmp/shot.png" giant 1 0 > /dev/null
    magick "$tmp/shot.png" -define webp:lossless=true "$out"
    rm -rf "$tmp"
}

stats_openrct2() {
    local save="$1" out="$2" tmp
    tmp="$(mktemp -d)"
    mkdir -p "$tmp/plugin"
    cp "$REPO_DIR/openrct2/stats.js" "$tmp/plugin/"
    sed -e 's/^advertise = .*/advertise = false/' -e 's/^listen_address = .*/listen_address = "127.0.0.1"/' \
        "$HOME/.config/OpenRCT2/config.ini" > "$tmp/config.ini"
    timeout 120 "$OPENRCT2_BIN" host "$save" --headless --port "$((20000 + RANDOM % 10000))" --user-data-path "$tmp" 2>&1 \
        | grep -m1 -o 'STATS {.*}' | sed 's/^STATS //' > "$out" || true
    rm -rf "$tmp"
}

openttd_sandbox() {
    local save="$1" tmp
    tmp="$(mktemp -d)"
    mkdir -p "$tmp/openttd/save" "$tmp/openttd/scripts"
    for dir in baseset newgrf content_download; do
        [ -e "$OPENTTD_USER_DIR/$dir" ] && ln -s "$OPENTTD_USER_DIR/$dir" "$tmp/openttd/$dir"
    done
    cp "$save" "$tmp/openttd/save/render.sav"
    echo "$tmp"
}

run_openttd() {
    local tmp="$1"
    shift
    XDG_DATA_HOME="$tmp" XDG_CONFIG_HOME="$tmp" XDG_STATE_HOME="$tmp" \
        timeout 300 "$OPENTTD_BIN" -x -s null -m null "$@" -g "$tmp/openttd/save/render.sav" 2>&1
}

render_openttd() {
    local save="$1" out="$2" tmp
    tmp="$(openttd_sandbox "$save")"
    printf 'screenshot giant shot\nquit\n' > "$tmp/openttd/scripts/game_start.scr"
    SDL_VIDEODRIVER=offscreen run_openttd "$tmp" -v sdl > /dev/null
    magick "$tmp/openttd/screenshot/shot.png" -resize 25% -quality 85 "$out"
    rm -rf "$tmp"
}

stats_openttd() {
    local save="$1" out="$2" tmp
    tmp="$(openttd_sandbox "$save")"
    printf 'getdate\ncompanies\nquit\n' > "$tmp/openttd/scripts/on_dedicated.scr"
    run_openttd "$tmp" -D 127.0.0.1:0 | parse_openttd_console > "$out"
    rm -rf "$tmp"
}

parse_openttd_console() {
    sed -nE \
        -e 's/^Date: (.*)$/date\t\1/p' \
        -e "s/^#:[0-9]+\(.*\) Company Name: '(.*)'  Year Founded: ([0-9]+)  Money: (-?[0-9]+)  Loan: ([0-9]+)  Value: (-?[0-9]+)  \(T:([0-9]+), R:([0-9]+), P:([0-9]+), S:([0-9]+)\) *$/company\t\1\t\2\t\3\t\4\t\5\t\6\t\7\t\8\t\9/p" \
        | jq -Rn '[inputs | split("\t")] | {
            date: (map(select(.[0] == "date"))[0][1]),
            companies: [.[] | select(.[0] == "company") | {
                name: .[1], founded: (.[2] | tonumber), money: (.[3] | tonumber), loan: (.[4] | tonumber),
                value: (.[5] | tonumber), trains: (.[6] | tonumber), roadVehicles: (.[7] | tonumber),
                planes: (.[8] | tonumber), ships: (.[9] | tonumber)
            }]
        }'
}

render_save() {
    local save="$1" game slug
    game="$(game_of "$save")"
    slug="$(slugify "$(save_name "$save")")"
    mkdir -p "$SITE_DIR/$game"
    echo "Rendering $game: $(save_name "$save")"
    "render_$game" "$save" "$SITE_DIR/$game/$slug.webp"
    magick "$SITE_DIR/$game/$slug.webp" -resize 320x -quality 80 "$SITE_DIR/$game/$slug.thumb.webp"
    "stats_$game" "$save" "$SITE_DIR/$game/$slug.json"
}

remove_orphaned_images() {
    local image slug game keep
    for image in "$SITE_DIR"/*/*; do
        [ -e "$image" ] || continue
        game="$(basename "$(dirname "$image")")"
        slug="$(basename "$image")"
        slug="${slug%.thumb.webp}"
        slug="${slug%.webp}"
        slug="${slug%.json}"
        keep=false
        while IFS= read -r save; do
            if [ "$(game_of "$save")" = "$game" ] && [ "$(slugify "$(save_name "$save")")" = "$slug" ]; then
                keep=true
            fi
        done < <(list_saves)
        $keep || rm -f "$image"
    done
}

last_played() {
    local date=""
    if git -C "$REPO_DIR" diff --quiet HEAD -- "$1" 2> /dev/null; then
        date="$(git -C "$REPO_DIR" log -1 --format=%cs -- "$1")"
    fi
    echo "${date:-$(date -r "$1" +%F)}"
}

JQ_FORMAT='
def commas: tostring | if length > 3 then (.[:-3] | commas) + "," + .[-3:] else . end;
def money: if . < 0 then "-&pound;" + ((0 - .) | commas) else "&pound;" + commas end;
def row($name; $val): "<tr><td>\($name)</td><td>\($val)</td></tr>";
'

stats_html_openrct2() {
    jq -r "$JQ_FORMAT"'
        ["March", "April", "May", "June", "July", "August", "September", "October"] as $months
        | "<table class=\"stats\">"
        + row("Date"; "\($months[.month]), Year \(.year)")
        + row("Guests"; .guests | commas)
        + row("Park rating"; "\(.rating) / 999")
        + row("Rides"; .rides)
        + row("Cash"; (.cash / 10 | floor) | money)
        + row("Loan"; (.loan / 10 | floor) | money)
        + row("Park value"; (.parkValue / 10 | floor) | money)
        + row("Company value"; (.companyValue / 10 | floor) | money)
        + "</table>"
    ' "$1"
}

stats_html_openttd() {
    jq -r "$JQ_FORMAT"'
        "<table class=\"stats\">"
        + row("Date"; .date)
        + ([.companies[] |
            "<tr><td colspan=\"2\" class=\"company\">\(.name | @html)</td></tr>"
            + row("Founded"; .founded)
            + row("Money"; .money | money)
            + row("Loan"; .loan | money)
            + row("Company value"; .value | money)
            + row("Vehicles"; "\(.trains) trains, \(.roadVehicles) road, \(.planes) planes, \(.ships) ships")
        ] | join(""))
        + "</table>"
    ' "$1"
}

stats_html() {
    local game="$1" stats="$2"
    [ -s "$stats" ] && "stats_html_$game" "$stats" || true
}

game_section() {
    local game="$1" title="$2" save name slug found=false
    echo "<h2>$title</h2>"
    while IFS= read -r save; do
        [ "$(game_of "$save")" = "$game" ] || continue
        [ -f "$SITE_DIR/$game/$(slugify "$(save_name "$save")").webp" ] || continue
        found=true
        name="$(html_escape "$(save_name "$save")")"
        slug="$(slugify "$(save_name "$save")")"
        echo "<div class=\"save\">"
        echo "<a href=\"$game/$slug.webp\"><img src=\"$game/$slug.thumb.webp\" width=\"320\" alt=\"$name\"></a>"
        echo "<div><h3><a href=\"$game/$slug.webp\">$name</a></h3>"
        echo "<p>Last saved: $(last_played "$save")</p>"
        stats_html "$game" "$SITE_DIR/$game/$slug.json"
        echo "</div>"
        echo "</div>"
    done < <(list_saves | sort)
    $found || echo '<p>No save games yet.</p>'
}

write_index() {
    cat > "$SITE_DIR/index.html" <<HTML
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Arjan's Game Corner</title>
<style>
body { max-width: 900px; margin: 0 auto; padding: 16px; font-family: sans-serif; line-height: 1.4; }
.save { display: flex; flex-wrap: wrap; gap: 16px; margin-bottom: 24px; }
.save h3 { margin: 0; }
.stats td { padding: 1px 12px 1px 0; }
.stats td.company { padding-top: 8px; font-weight: bold; }
footer { color: #888; font-size: 12px; }
</style>
</head>
<body>
<h1>Arjan's Game Corner</h1>
$(game_section openrct2 "OpenRCT2")
$(game_section openttd "OpenTTD")
<footer>Last updated: $(date +%F)</footer>
</body>
</html>
HTML
}

main() {
    mkdir -p "$SITE_DIR"

    local save
    if [ "$#" -eq 0 ]; then
        while IFS= read -r save; do render_save "$save"; done < <(list_saves)
    else
        for save in "$@"; do
            [ -f "$save" ] && render_save "$(realpath "$save")"
        done
    fi

    remove_orphaned_images
    write_index
    echo "Site written to $SITE_DIR"
}

main "$@"
