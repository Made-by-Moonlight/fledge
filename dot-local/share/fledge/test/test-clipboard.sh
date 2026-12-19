#!/usr/bin/env bash
# Universal copy/paste/cut helper: terminal tag / class fallback vs regular apps.
set -uo pipefail
HERE="$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")" && pwd)"
REPO="$(cd "$HERE/../../../.." && pwd)"
# shellcheck source=SCRIPTDIR/../../../../cachyos/install/test/lib.sh
source "$REPO/cachyos/install/test/lib.sh"
CLIP="$HERE/../bin/fledge-clipboard"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

# Stub hyprctl returns the JSON in $MOCK_WIN; stub fledge logs its args.
cat >"$T/hyprctl" <<'EOF'
#!/usr/bin/env bash
if [[ -n "${MOCK_WIN:-}" ]]; then
  printf '%s' "$MOCK_WIN"
else
  printf '{}'
fi
EOF
chmod +x "$T/hyprctl"

cat >"$T/fledge" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*"
EOF
chmod +x "$T/fledge"

run() {
  local win="$1" action="$2"
  MOCK_WIN="$win" HYPRCTL="$T/hyprctl" FLEDGE_BIN="$T/fledge" "$CLIP" "$action" 2>&1
}

# Non-terminal app: Ctrl+C / Ctrl+V / Ctrl+X
check "gui copy sends CTRL+C" \
  'hypr dispatch hl.dsp.send_shortcut({ mods = "CTRL", key = "C", window = "activewindow" })' \
  "$(run '{"class":"zen","tags":["firefox-based-browser"]}' copy)"
check "gui paste sends CTRL+V" \
  'hypr dispatch hl.dsp.send_shortcut({ mods = "CTRL", key = "V", window = "activewindow" })' \
  "$(run '{"class":"zen","tags":["firefox-based-browser"]}' paste)"
check "gui cut sends CTRL+X" \
  'hypr dispatch hl.dsp.send_shortcut({ mods = "CTRL", key = "X", window = "activewindow" })' \
  "$(run '{"class":"zen","tags":["firefox-based-browser"]}' cut)"

# Terminal via Hyprland tag: Ctrl+Insert / Shift+Insert / no-op cut
check "tagged terminal copy sends CTRL+Insert" \
  'hypr dispatch hl.dsp.send_shortcut({ mods = "CTRL", key = "Insert", window = "activewindow" })' \
  "$(run '{"class":"custom-term","tags":["terminal"]}' copy)"
check "tagged terminal paste sends SHIFT+Insert" \
  'hypr dispatch hl.dsp.send_shortcut({ mods = "SHIFT", key = "Insert", window = "activewindow" })' \
  "$(run '{"class":"custom-term","tags":["terminal"]}' paste)"
check "tagged terminal cut is a no-op" \
  "" \
  "$(run '{"class":"custom-term","tags":["terminal"]}' cut)"

# Terminal via class fallback (no tag present)
check "ghostty class fallback copy sends CTRL+Insert" \
  'hypr dispatch hl.dsp.send_shortcut({ mods = "CTRL", key = "Insert", window = "activewindow" })' \
  "$(run '{"class":"com.mitchellh.ghostty","tags":[]}' copy)"
check "kitty class fallback paste sends SHIFT+Insert" \
  'hypr dispatch hl.dsp.send_shortcut({ mods = "SHIFT", key = "Insert", window = "activewindow" })' \
  "$(run '{"class":"kitty"}' paste)"
check "alacritty class fallback cut is a no-op" \
  "" \
  "$(run '{"class":"Alacritty"}' cut)"

# Invalid usage exits 2
rc=0
"$CLIP" nope >/dev/null 2>&1 || rc=$?
check "invalid action exits 2" 2 "$rc"

exit $fail
