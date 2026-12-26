# Wrapped by default.nix, which sets THEMES, DEFAULT_THEME, TEMPLATES, ADW_GTK3
# and PATH.
#
# Renders every file in TEMPLATES to the same name in the state directory, so
# supporting another app means adding a template (plus a live reload below, if
# the app has one).

usage() {
  cat >&2 <<EOF
usage: theme-switch NAME       switch to a theme
       theme-switch --list     print theme names
       theme-switch --json     print every theme in full
       theme-switch --render   rewrite the current theme's files, nothing else
       theme-switch --restore  set up the current theme at login, no transition
EOF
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

state="${XDG_STATE_HOME:-$HOME/.local/state}/theme"
mkdir -p "$state"

field() { sed -n "s/^  \"$1\": \"\(.*\)\",\$/\1/p" "$2"; }

mode=switch
name="$1"
case "$1" in
  --render | --restore)
    mode="${1#--}"
    # The last theme chosen, unless it was never set or has been uninstalled.
    name="$(field name "$state/theme.json" 2>/dev/null || true)"
    [[ -n "$name" && -f "$THEMES/$name.json" ]] || name="$DEFAULT_THEME"
    ;;
  -*) usage ;;
esac

theme="$THEMES/$name.json"
if [[ "$name" == */* || ! -f "$theme" ]]; then
  echo "theme-switch: unknown theme '$name' (see --list)" >&2
  exit 1
fi
# Already decoded (see default.nix), which is most of what a switch would wait for.
wallpaper="$THEMES/$name.ppm"

variant="$(field variant "$theme")"
data="${XDG_DATA_HOME:-$HOME/.local/share}/themes"
gtk_theme="quickshell-$name"

# Running apps follow both of these live: GTK 3 reloads when the theme name
# changes, and Electron, browsers and libadwaita watch color-scheme through
# the desktop portal.
set_desktop_theme() {
  local key=/org/gnome/desktop/interface
  dconf write "$key/color-scheme" "'prefer-$variant'" &&
    dconf write "$key/gtk-theme" "'$gtk_theme'" ||
    echo "theme-switch: could not set the desktop theme" >&2
}

# Runs right after awww-daemon starts, so give it a moment to come up. The
# daemon also reloads each monitor's last picture from its cache, which is out
# of date if the theme changed while it wasn't running, and that can land after
# ours. So only stop once every monitor has kept the right one for a second.
if [ "$mode" = restore ]; then
  set_desktop_theme
  steady=0
  for _ in {1..50}; do
    if monitors="$(awww query 2>/dev/null)"; then
      if [ -z "$monitors" ] || grep -qvF "$wallpaper" <<<"$monitors"; then
        steady=0
        awww img "$wallpaper" --transition-type none || true
      else
        steady=$((steady + 1))
        [ "$steady" -lt 10 ] || exit 0
      fi
    fi
    sleep 0.1
  done
  echo "theme-switch: could not set the wallpaper on every monitor" >&2
  exit 1
fi

# Overlapping switches would interleave their files; the last one waits.
exec 9>"$state/.lock"
flock 9

# Fills in templates with a theme: render THEME_FILE OUT_DIR TEMPLATE...
render() {
  local theme="$1" out="$2" config="$2/.matugen.toml" template file
  shift 2
  echo "[config]" >"$config"
  for template in "$@"; do
    file="${template##*/}"
    printf '[templates."%s"]\ninput_path = "%s"\noutput_path = "%s"\n' \
      "${file%%.*}" "$template" "$out/$file" >>"$config"
  done
  matugen --quiet --config "$config" json "$theme"
}

# Staged inside the state directory so each mv below is an atomic rename and
# no app ever reads a half-written file.
staging="$(mktemp -d "$state/.staging.XXXXXX")"
trap 'rm -rf "$staging"' EXIT

# A GTK 3 theme per wallpaper, not user CSS: GTK reads user CSS only at
# startup, and its colors would then override every later theme.
gtk_theme_for() {
  local file="$THEMES/$1.json" dir="$data/quickshell-$1/gtk-3.0" adw="adw-gtk3"
  [ "$(field variant "$file")" = light ] || adw="adw-gtk3-dark"
  mkdir -p "$dir" "$staging/.gtk"
  render "$file" "$staging/.gtk" "$TEMPLATES/gtk.css"
  {
    echo "@import url(\"file://$ADW_GTK3/$adw/gtk-3.0/gtk.css\");"
    cat "$staging/.gtk/gtk.css"
  } >"$staging/.gtk/full.css"
  mv "$staging/.gtk/full.css" "$dir/gtk.css"
}

if [ "$mode" = render ]; then
  for file in "$THEMES"/*.json; do gtk_theme_for "$(basename "$file" .json)"; done
  for dir in "$data"/quickshell-*; do
    [ -f "$THEMES/${dir##*/quickshell-}.json" ] || rm -rf "$dir"
  done
else
  # Before anything else: browsers are the slowest to follow, by far.
  [ -f "$data/$gtk_theme/gtk-3.0/gtk.css" ] || gtk_theme_for "$name"
  set_desktop_theme &
fi

# Left to run beside the rest: the colors take about as long to render as the
# picture to load, so neither waits for the other. It grows out of the island
# (awww's y axis starts at the bottom).
show_wallpaper() {
  if ! awww query >/dev/null 2>&1; then
    echo "theme-switch: awww-daemon is not running, wallpaper unchanged" >&2
    return
  fi
  awww img "$wallpaper" \
    --transition-type "${THEME_TRANSITION:-grow}" \
    --transition-pos 0.5,1.0 \
    --transition-bezier .2,.6,.3,1 \
    --transition-duration "${THEME_TRANSITION_DURATION:-0.7}" \
    --transition-fps "${THEME_TRANSITION_FPS:-120}" ||
    echo "theme-switch: could not set the wallpaper" >&2
}
if [ "$mode" = switch ]; then show_wallpaper & fi

render "$theme" "$staging" "$TEMPLATES"/*
install -m 644 "$theme" "$staging/theme.json"

# The bar and Neovim follow these files by themselves.
mv "$staging"/* "$state"
[ "$mode" = switch ] || exit 0

# qt5ct and qt6ct make running apps re-read their colors when anything changes
# in these directories.
for dir in "${XDG_CONFIG_HOME:-$HOME/.config}"/qt{5,6}ct; do
  [ ! -d "$dir" ] || rm -f "$(mktemp "$dir/.reload.XXXXXX")"
done &

if [ -n "${SWAYSOCK:-}" ]; then
  swaymsg -q -- "$(paste -sd ';' "$state/sway.conf")" || true
fi &

# Open foot windows don't re-read their config, so recolor them with escape
# codes written to the terminals of foot's child shells.
foots="$(pgrep -u "$UID" -x -d , foot || true)"
if [ -n "$foots" ]; then
  for tty in $(ps -o tty= --ppid "$foots" | sort -u); do
    case "$tty" in
      pts/*) cat "$state/terminal.seq" 2>/dev/null >"/dev/$tty" || true ;;
    esac
  done
fi

wait
