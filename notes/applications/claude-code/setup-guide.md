# Claude Code setup guide: model, theme, and usage status line

Added: 2026-12-01
Topic: applications
Status: to-review

Two files in `~/.claude/` set the default model and theme and show context and rate-limit usage in the status line. The status line script needs `jq`, `bash`, `awk`, and a UTF-8 terminal.

| File | Purpose |
| --- | --- |
| `~/.claude/settings.json` | Default model, theme, and the status line command |
| `~/.claude/statusline-command.sh` | Prints the status line from the JSON Claude Code sends on stdin |

## `~/.claude/settings.json`

```json
{
  "model": "sonnet",
  "statusLine": {
    "type": "command",
    "command": "bash ~/.claude/statusline-command.sh"
  },
  "theme": "dark"
}
```

## `~/.claude/statusline-command.sh`

```bash
#!/bin/bash
# Status line: model name (with context window size) + 5h/7d rate-limit usage bars.
input=$(cat)

model=$(echo "$input" | jq -r '.model.display_name // "Claude"' | sed -E 's/ *\([^)]*context\)//')
ctx_size=$(echo "$input" | jq -r '.context_window.context_window_size // empty')

# Format context window size as e.g. "1M" / "200K", but only if the model's
# display_name doesn't already include a "(... context)" label itself.
ctx_label=""
if [[ "$model" != *"context)"* ]] && [ -n "$ctx_size" ] && [ "$ctx_size" -gt 0 ] 2>/dev/null; then
  if [ "$ctx_size" -ge 1000000 ]; then
    ctx_label=" ($(awk -v n="$ctx_size" 'BEGIN{printf "%g", n/1000000}')M context)"
  elif [ "$ctx_size" -ge 1000 ]; then
    ctx_label=" ($(awk -v n="$ctx_size" 'BEGIN{printf "%g", n/1000}')K context)"
  else
    ctx_label=" (${ctx_size} context)"
  fi
fi

# Render a 10-block usage bar (filled = used_percentage, rounded to nearest block)
bar() {
  local pct="$1"
  local filled
  filled=$(awk -v p="$pct" 'BEGIN{v=int(p/10+0.5); if(v<0)v=0; if(v>10)v=10; print v}')
  local empty=$((10 - filled))
  local out=""
  for ((i = 0; i < filled; i++)); do out+="█"; done
  for ((i = 0; i < empty; i++)); do out+="░"; done
  echo "$out"
}

five_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
week_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

dir=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
line="${model}"
[ -n "$dir" ] && line="${line} | ${dir##*/}"


# Session token usage (total in+out) and current context fill
fmt() { awk -v n="$1" 'BEGIN{if(n>=1000000)printf "%.1fM",n/1e6; else if(n>=1000)printf "%.1fK",n/1e3; else printf "%d",n}'; }
ctx_used=$(echo "$input" | jq -r '(.context_window.current_usage // empty) | ((.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0))')
if [ -z "$ctx_used" ]; then
  ctx_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
  [ -n "$ctx_pct" ] && [ -n "$ctx_size" ] && ctx_used=$(awk -v p="$ctx_pct" -v n="$ctx_size" 'BEGIN{printf "%d", p*n/100}')
fi
[ -n "$ctx_used" ] && line="${line} | Ctx $(fmt "$ctx_used")"

if [ -n "$five_pct" ]; then
  line="${line} | 5h $(bar "$five_pct") $(awk -v p="$five_pct" 'BEGIN{printf "%.0f", p}')%"
fi

if [ -n "$week_pct" ]; then
  line="${line} | Week $(bar "$week_pct") $(awk -v p="$week_pct" 'BEGIN{printf "%.0f", p}')%"
fi

GREEN='\033[32m'
RESET='\033[0m'
printf "${GREEN}%s${RESET}" "$line"
```

## Test

Pipe made-up JSON into the script:

```bash
echo '{"model":{"display_name":"Sonnet"},"workspace":{"current_dir":"/home/user/projects/demo"},"context_window":{"context_window_size":200000,"current_usage":{"input_tokens":12000,"cache_creation_input_tokens":3000,"cache_read_input_tokens":45000}},"rate_limits":{"five_hour":{"used_percentage":42},"seven_day":{"used_percentage":17}}}' | bash ~/.claude/statusline-command.sh
```

Expected output:

```text
Sonnet | demo | Ctx 60.0K | 5h ████░░░░░░ 42% | Week ██░░░░░░░░ 17%
```

## Quick fixes

| Symptom | Fix |
| --- | --- |
| No status line | Check the JSON with `jq . ~/.claude/settings.json`, then restart Claude Code |
| Only `Claude` shown | Install `jq` (`sudo apt install jq`) |
| No `5h` or `Week` segment | The session sent no rate-limit data. This is expected for some accounts |
| Broken bar characters | Use a UTF-8 locale and a font with block characters |

## Verification

These are the files I use. I did not run the test above while writing this note.
