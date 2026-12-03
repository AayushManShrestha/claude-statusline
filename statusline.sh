#!/bin/bash
# Claude Code statusline: starship-flavoured prompt + context bar + session cost.
# Mirrors ~/.config/starship.toml (directory/git_branch/git_status/character)
# then appends model, a 10-cell context gauge, total_cost_usd, and finally
# rate-limit usage (5h / 7d / spend) when Claude Code reports it.
input=$(cat)

# --- JSON field reader: jq, else python3, else empty (never blanks the line) ---
jqget() {
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null
  elif command -v python3 >/dev/null 2>&1; then
    printf '%s' "$input" | python3 -c '
import json,sys
path=sys.argv[1].lstrip(".").split(".")
try: v=json.load(sys.stdin)
except Exception: sys.exit(0)
for k in path:
    if isinstance(v,dict) and k in v: v=v[k]
    else: sys.exit(0)
if v is not None: print(v)
' "$1" 2>/dev/null
  fi
}

R=$'\033[0m'
DIR=$'\033[1;38;5;45m'        # bright cyan, bold
SUB=$'\033[38;5;80m'          # softer cyan for path below repo root
BRANCH=$'\033[3;38;5;177m'    # italic orchid
GSTAT=$'\033[38;5;215m'       # amber
CHAR=$'\033[1;38;5;83m'       # bright green
MODEL=$'\033[38;5;111m'       # soft blue
SEP=$'\033[38;5;240m'         # dim separator
EMPTY=$'\033[38;5;238m'       # unfilled bar cells
COST=$'\033[38;5;114m'        # green

cwd=$(jqget '.workspace.current_dir')
[ -z "$cwd" ] && cwd=$(jqget '.cwd')
[ -z "$cwd" ] && cwd="$PWD"

# --- [directory]: truncation_length = 2, truncation_symbol = "…/" ---
display_dir="$cwd"
[ -n "$HOME" ] && display_dir="${cwd/#$HOME/\~}"

truncate2() {
  local p="$1" pre="$2"
  local IFS='/' raw=() parts=()
  read -ra raw <<< "$p"
  local x
  for x in "${raw[@]}"; do [ -n "$x" ] && parts+=("$x"); done
  local n=${#parts[@]}
  if [ "$n" -gt 2 ]; then
    printf '%s%s/%s' "$pre" "${parts[$((n-2))]}" "${parts[$((n-1))]}"
  else
    printf '%s' "$p"
  fi
}

repo_root=$(git -C "$cwd" --no-optional-locks rev-parse --show-toplevel 2>/dev/null)
if [ -n "$repo_root" ]; then
  repo_name=$(basename "$repo_root")
  rel="${cwd#"$repo_root"}"
  [ -n "$rel" ] && rel=$(truncate2 "$rel" '/…/')
  dir_segment=$(printf '%s%s%s%s%s' "$DIR" "$repo_name" "$SUB" "$rel" "$R")
else
  dir_segment=$(printf '%s%s%s' "$DIR" "$(truncate2 "$display_dir" '…/')" "$R")
fi

# --- [git_branch] + [git_status] ---
branch=""; branch_segment=""; status_segment=""
if [ -n "$repo_root" ]; then
  branch=$(git -C "$cwd" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null)
  [ -n "$branch" ] && branch_segment=$(printf ' %s%s%s' "$BRANCH" "$branch" "$R")
fi
if [ -n "$branch" ]; then
  s=""
  upstream=$(git -C "$cwd" --no-optional-locks rev-parse --abbrev-ref '@{u}' 2>/dev/null)
  if [ -n "$upstream" ]; then
    counts=$(git -C "$cwd" --no-optional-locks rev-list --left-right --count '@{u}...HEAD' 2>/dev/null)
    behind=$(printf '%s' "$counts" | awk '{print $1}')
    ahead=$(printf '%s' "$counts" | awk '{print $2}')
    if [ -n "$ahead" ] && [ -n "$behind" ]; then
      if   [ "$ahead" -gt 0 ] && [ "$behind" -gt 0 ]; then s="${s}⇕⇡${ahead}⇣${behind} "
      elif [ "$ahead" -gt 0 ];  then s="${s}⇡${ahead} "
      elif [ "$behind" -gt 0 ]; then s="${s}⇣${behind} "
      fi
    fi
  fi
  porcelain=$(git -C "$cwd" --no-optional-locks status --porcelain 2>/dev/null)
  if [ -n "$porcelain" ]; then
    printf '%s' "$porcelain" | grep -qE '^(UU|AA|DD)' && s="${s} "
    printf '%s' "$porcelain" | grep -q  '^??'          && s="${s}? "
    printf '%s' "$porcelain" | grep -qE '^.M'          && s="${s} "
  else
    s="${s} "
  fi
  [ -n "$s" ] && status_segment=$(printf ' %s%b%s' "$GSTAT" "$s" "$R")
fi

character=$(printf '%s❯%s' "$CHAR" "$R")

# --- model ---
model=$(jqget '.model.display_name')
model_segment=""
[ -n "$model" ] && model_segment=$(printf ' %s%s%s' "$MODEL" "$model" "$R")

# --- context gauge: 10 cells, colour steps with usage ---
pct=$(jqget '.context_window.used_percentage')
ctx_segment=""
if [ -n "$pct" ]; then
  p=${pct%%.*}; [ -z "$p" ] && p=0
  [ "$p" -lt 0 ] && p=0; [ "$p" -gt 100 ] && p=100
  filled=$(( (p + 5) / 10 ))
  [ "$filled" -eq 0 ] && [ "$p" -gt 0 ] && filled=1
  if   [ "$p" -ge 90 ]; then BAR=$'\033[1;38;5;203m'   # red
  elif [ "$p" -ge 75 ]; then BAR=$'\033[38;5;208m'     # orange
  elif [ "$p" -ge 50 ]; then BAR=$'\033[38;5;221m'     # yellow
  else                       BAR=$'\033[38;5;78m'      # green
  fi
  bar=""
  i=0; while [ "$i" -lt "$filled" ]; do bar="${bar}█"; i=$((i+1)); done
  gap="";  i=0; while [ "$i" -lt $((10-filled)) ]; do gap="${gap}░"; i=$((i+1)); done
  ctx_segment=$(printf ' %s·%s %s%b%s%b%s %s%d%%%s' \
    "$SEP" "$R" "$BAR" "$bar" "$EMPTY$(printf '%b' "$gap")" "" "$R" "$BAR" "$p" "$R")
fi

# --- session cost ---
cost=$(jqget '.cost.total_cost_usd')
cost_segment=""
if [ -n "$cost" ]; then
  cost_fmt=$(printf '%.2f' "$cost" 2>/dev/null) || cost_fmt=""
  [ -n "$cost_fmt" ] && cost_segment=$(printf ' %s·%s %s$%s%s' "$SEP" "$R" "$COST" "$cost_fmt" "$R")
fi

# --- rate limits: 5h / 7d (and spend_limit if present, e.g. behind a gateway) ---
# Distinct blue/violet/pink/red ramp so this reads as separate from the
# green/yellow/orange/red context gauge above.
rl_color() {
  local p="$1"
  local pi=${p%%.*}; [ -z "$pi" ] && pi=0
  if   [ "$pi" -ge 90 ]; then printf '\033[1;38;5;198m'  # hot pink/red (critical)
  elif [ "$pi" -ge 75 ]; then printf '\033[38;5;135m'    # violet
  elif [ "$pi" -ge 50 ]; then printf '\033[38;5;68m'     # steel blue
  else                        printf '\033[38;5;67m'     # muted blue
  fi
}

# Compact countdown to a reset epoch: "2h13m", "47m", "1d3h". Empty if absent/past.
RLDIM=$'\033[38;5;244m'
rl_reset() {
  local at="$1" now delta d h m
  [ -z "$at" ] && return
  case "$at" in (*[!0-9]*) return;; esac
  now=$(date +%s)
  delta=$(( at - now ))
  [ "$delta" -le 0 ] && return
  d=$(( delta / 86400 )); h=$(( (delta % 86400) / 3600 )); m=$(( (delta % 3600) / 60 ))
  if   [ "$d" -gt 0 ]; then printf '%dd%dh' "$d" "$h"
  elif [ "$h" -gt 0 ]; then printf '%dh%dm' "$h" "$m"
  else                      printf '%dm' "$m"
  fi
}

rl_five=$(jqget '.rate_limits.five_hour.used_percentage')
rl_week=$(jqget '.rate_limits.seven_day.used_percentage')
rl_spend=$(jqget '.rate_limits.spend_limit.used_percentage')
rl_five_at=$(rl_reset "$(jqget '.rate_limits.five_hour.resets_at')")
rl_week_at=$(rl_reset "$(jqget '.rate_limits.seven_day.resets_at')")
rl_spend_at=$(rl_reset "$(jqget '.rate_limits.spend_limit.resets_at')")

rl_parts=""
if [ -n "$rl_five" ]; then
  c=$(rl_color "$rl_five")
  rl_parts="${rl_parts}${c}5h $(printf '%.0f' "$rl_five")%${R}"
  [ -n "$rl_five_at" ] && rl_parts="${rl_parts}${RLDIM} ⟳${rl_five_at}${R}"
fi
if [ -n "$rl_week" ]; then
  c=$(rl_color "$rl_week")
  [ -n "$rl_parts" ] && rl_parts="${rl_parts} ${SEP}|${R} "
  rl_parts="${rl_parts}${c}7d $(printf '%.0f' "$rl_week")%${R}"
  [ -n "$rl_week_at" ] && rl_parts="${rl_parts}${RLDIM} ⟳${rl_week_at}${R}"
fi
if [ -n "$rl_spend" ]; then
  c=$(rl_color "$rl_spend")
  [ -n "$rl_parts" ] && rl_parts="${rl_parts} ${SEP}|${R} "
  rl_parts="${rl_parts}${c}spend $(printf '%.0f' "$rl_spend")%${R}"
  [ -n "$rl_spend_at" ] && rl_parts="${rl_parts}${RLDIM} ⟳${rl_spend_at}${R}"
fi

rl_segment=""
[ -n "$rl_parts" ] && rl_segment=$(printf ' %s|%s %b' "$SEP" "$R" "$rl_parts")

printf '%s%s%s %s%s%s%s%s\n' \
  "$dir_segment" "$branch_segment" "$status_segment" \
  "$character" "$model_segment" "$ctx_segment" "$cost_segment" "$rl_segment"
