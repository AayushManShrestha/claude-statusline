# claude-statusline

A [Claude Code](https://claude.com/claude-code) status line in the style of a
[Starship](https://starship.rs) prompt, with a context-window gauge, session
cost and plan rate-limit usage.

```
claude-statusline main  ❯ Opus 5.5 · ████░░░░░░ 42% · $1.23 | 5h 31% ⟳2h10m | 7d 58% ⟳2d7h
```

## What it shows

| Segment | Source | Notes |
| --- | --- | --- |
| Directory | `workspace.current_dir` | Repo name, then the path inside the repo shortened to its last two parts. Outside a repo, `~`-relative and shortened the same way. |
| Git branch | `git rev-parse` | Italic orchid. |
| Git status | `git status --porcelain` | `⇡n` ahead, `⇣n` behind, conflict, `?` untracked, modified, a check mark when clean. |
| Model | `model.display_name` | |
| Context gauge | `context_window.used_percentage` | 10 cells; green under 50%, yellow 50–74%, orange 75–89%, red 90%+. |
| Cost | `cost.total_cost_usd` | Session total in USD. |
| Rate limits | `rate_limits.five_hour` / `seven_day` / `spend_limit` | Percent used plus a countdown to reset (`⟳2h10m`). Uses a blue/violet/pink scale so it doesn't look like the context gauge. Shown only when Claude Code reports these limits. |

A segment whose data is missing is left out, so the line never comes out blank.

## Requirements

- bash and git
- `jq`, or `python3` as a fallback, for reading the JSON Claude Code sends
- A [Nerd Font](https://www.nerdfonts.com) in your terminal for the git-status icons

## Install

```bash
git clone https://github.com/AayushManShrestha/claude-statusline.git
cd claude-statusline
./install.sh          # copy into ~/.claude
./install.sh --link   # or symlink, so `git pull` updates it in place
```

The installer:

1. Puts the script at `~/.claude/statusline-command.sh`, backing up any different file already there.
2. Sets `statusLine` in `~/.claude/settings.json` using `jq`, leaving every other key alone.

It respects `CLAUDE_CONFIG_DIR` if you set it.

### Manual install

Copy `statusline.sh` anywhere and add this to `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash /path/to/statusline.sh"
  }
}
```

## Testing it

Pipe sample JSON in to see the output without starting Claude Code:

```bash
echo '{
  "workspace": {"current_dir": "'"$PWD"'"},
  "model": {"display_name": "Opus 5.5"},
  "context_window": {"used_percentage": 42},
  "cost": {"total_cost_usd": 1.23},
  "rate_limits": {
    "five_hour": {"used_percentage": 31, "resets_at": '"$(( $(date +%s) + 7800 ))"'},
    "seven_day": {"used_percentage": 58, "resets_at": '"$(( $(date +%s) + 200000 ))"'}
  }
}' | ./statusline.sh
```

## Customising

Colours are 256-colour ANSI codes defined near the top of `statusline.sh`
(`DIR`, `BRANCH`, `GSTAT`, `MODEL`, `COST`, …), and the gauge and rate-limit
thresholds sit next to the code that draws them.

## License

MIT
