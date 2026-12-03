#!/usr/bin/env bash
# Install the statusline into ~/.claude and point Claude Code's settings at it.
#
#   ./install.sh           copy statusline.sh to ~/.claude/statusline-command.sh
#   ./install.sh --link    symlink instead, so `git pull` updates it in place
set -euo pipefail

CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/statusline.sh"
DEST="$CLAUDE_DIR/statusline-command.sh"
SETTINGS="$CLAUDE_DIR/settings.json"

mkdir -p "$CLAUDE_DIR"

if [ -e "$DEST" ] && [ ! -L "$DEST" ] && ! cmp -s "$SRC" "$DEST"; then
  backup="$DEST.bak.$(date +%Y%m%d%H%M%S)"
  cp "$DEST" "$backup"
  echo "Backed up existing statusline to $backup"
fi

if [ "${1:-}" = "--link" ]; then
  ln -sfn "$SRC" "$DEST"
  echo "Linked $DEST -> $SRC"
else
  rm -f "$DEST"
  cp "$SRC" "$DEST"
  chmod +x "$DEST"
  echo "Installed $DEST"
fi

cmd="bash $DEST"
if ! command -v jq >/dev/null 2>&1; then
  echo
  echo "jq not found; add this to $SETTINGS yourself:"
  printf '  "statusLine": { "type": "command", "command": "%s" }\n' "$cmd"
  exit 0
fi

[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
tmp="$(mktemp)"
jq --arg cmd "$cmd" '.statusLine = {type: "command", command: $cmd}' "$SETTINGS" > "$tmp"
cat "$tmp" > "$SETTINGS"   # write in place so file permissions are kept
rm -f "$tmp"
echo "Set statusLine in $SETTINGS"
echo "Restart Claude Code (or start a new session) to see it."
