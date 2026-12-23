#!/bin/bash
# Claude Code custom status line:
# Model | Dir | Session context tokens used | 5h limit bar | Weekly limit bar
input=$(cat)

model=$(printf '%s' "$input" | jq -r '.model.display_name // "Claude"' | sed -E 's/ *\([^)]*context\)//')
ctx_size=$(printf '%s' "$input" | jq -r '.context_window.context_window_size // empty')

# Render a 10-block usage bar (filled = used_percentage, rounded to nearest block)
bar() {
  local pct="$1"
  local filled
  filled=$(LC_NUMERIC=C awk -v p="$pct" 'BEGIN{v=int(p/10+0.5); if(v<0)v=0; if(v>10)v=10; print v}')
  local empty=$((10 - filled))
  local out=""
  local i
  for ((i = 0; i < filled; i++)); do out+="█"; done
  for ((i = 0; i < empty; i++)); do out+="░"; done
  printf '%s' "$out"
}

five_pct=$(printf '%s' "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
week_pct=$(printf '%s' "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

dir=$(printf '%s' "$input" | jq -r '.workspace.current_dir // .cwd // empty')
line="${model}"
[ -n "$dir" ] && line="${line} | ${dir##*/}"

# Current context fill (input + cache creation + cache read tokens)
fmt() {
  LC_NUMERIC=C awk -v n="$1" 'BEGIN{
    if (n >= 1000000) printf "%.1fM", n / 1e6;
    else if (n >= 1000) printf "%.1fK", n / 1e3;
    else printf "%d", n;
  }'
}

ctx_used=$(printf '%s' "$input" | jq -r '(.context_window.current_usage // empty) | ((.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0))')
if [ -z "$ctx_used" ]; then
  ctx_pct=$(printf '%s' "$input" | jq -r '.context_window.used_percentage // empty')
  [ -n "$ctx_pct" ] && [ -n "$ctx_size" ] && ctx_used=$(LC_NUMERIC=C awk -v p="$ctx_pct" -v n="$ctx_size" 'BEGIN{printf "%d", p*n/100}')
fi
[ -n "$ctx_used" ] && line="${line} | Ctx $(fmt "$ctx_used")"

if [ -n "$five_pct" ]; then
  line="${line} | 5h $(bar "$five_pct") $(LC_NUMERIC=C awk -v p="$five_pct" 'BEGIN{printf "%.0f", p}')%"
fi

if [ -n "$week_pct" ]; then
  line="${line} | Week $(bar "$week_pct") $(LC_NUMERIC=C awk -v p="$week_pct" 'BEGIN{printf "%.0f", p}')%"
fi

GREEN='\033[32m'
RESET='\033[0m'
printf "${GREEN}%s${RESET}" "$line"
