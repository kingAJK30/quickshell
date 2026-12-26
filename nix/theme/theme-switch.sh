# Wrapped by default.nix, which sets THEMES, TEMPLATES and PATH.
#
# Renders every file in TEMPLATES to the same name in the state directory, so
# supporting another app means adding a template (plus a live reload below, if
# the app has one).

usage() {
  echo "usage: theme-switch NAME | --list | --json" >&2
  exit 2
}

[ $# -eq 1 ] || usage

if [ "$1" = --list ]; then
  for file in "$THEMES"/*.json; do basename "$file" .json; done
  exit
fi

# Every theme in full, as one array, for the bar's picker.
if [ "$1" = --json ]; then
  separator="["
  for file in "$THEMES"/*.json; do
    echo "$separator"
    cat "$file"
    separator=","
  done
  echo "]"
  exit
fi

theme="$THEMES/$1.json"
if [[ "$1" == */* || ! -f "$theme" ]]; then
  echo "theme-switch: unknown theme '$1' (see --list)" >&2
  exit 1
fi

state="${XDG_STATE_HOME:-$HOME/.local/state}/theme"
mkdir -p "$state"

# Overlapping switches would interleave their files; the last one waits.
exec 9>"$state/.lock"
flock 9

# Staged inside the state directory so each mv below is an atomic rename and
# no app ever reads a half-written file.
staging="$(mktemp -d "$state/.staging.XXXXXX")"
trap 'rm -rf "$staging"' EXIT

config="$staging/.matugen.toml"
echo "[config]" >"$config"
for template in "$TEMPLATES"/*; do
  file="$(basename "$template")"
  printf '[templates."%s"]\ninput_path = "%s"\noutput_path = "%s"\n' \
    "${file%%.*}" "$template" "$staging/$file" >>"$config"
done
matugen --quiet --config "$config" json "$theme"
install -m 644 "$theme" "$staging/theme.json"

# The wallpaper goes first: this returns once the image is decoded and the
# transition starts, so the colors below change along with it.
wallpaper="$(sed -n 's/^  "wallpaper": "\(.*\)",$/\1/p' "$theme")"
if awww query >/dev/null 2>&1; then
  # Grows out of the island (awww's y axis starts at the bottom). The curve
  # starts fast because the colors below switch at once.
  awww img "$wallpaper" \
    --transition-type grow \
    --transition-pos 0.5,1.0 \
    --transition-bezier .2,.6,.3,1 \
    --transition-duration "${THEME_TRANSITION_DURATION:-1.2}" \
    --transition-fps "${THEME_TRANSITION_FPS:-120}" ||
    echo "theme-switch: could not set the wallpaper" >&2
else
  echo "theme-switch: awww-daemon is not running, wallpaper unchanged" >&2
fi

for template in "$TEMPLATES"/*; do
  file="$(basename "$template")"
  mv "$staging/$file" "$state/$file"
done
mv "$staging/theme.json" "$state/theme.json"

if [ -n "${SWAYSOCK:-}" ]; then
  while read -r line; do
    [ -z "$line" ] || swaymsg -q -- "$line" || true
  done <"$state/sway.conf"
fi

# Open foot windows don't re-read their config, so recolor them with escape
# codes written to the terminals of foot's child shells.
for foot in $(pgrep -u "$UID" -x foot || true); do
  for tty in $(ps -o tty= --ppid "$foot" | sort -u); do
    case "$tty" in
      pts/*) cat "$state/terminal.seq" 2>/dev/null >"/dev/$tty" || true ;;
    esac
  done
done
