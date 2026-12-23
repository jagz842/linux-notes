#!/bin/bash
# Antigravity CLI custom status line:
# Model | Dir | Git branch | Session context tokens used | 5h limit % used | Weekly limit % used
set -euo pipefail

input=$(cat || true)
[ -z "$input" ] && input='{}'

model="Antigravity"
dir=""
vcs_branch=""
ctx_used="0"
ctx_size="0"
five_pct=""
week_pct=""

# Extract fields in a single jq pass
{
  IFS= read -r model || true
  IFS= read -r dir || true
  IFS= read -r vcs_branch || true
  IFS= read -r ctx_used || true
  IFS= read -r ctx_size || true
  IFS= read -r five_pct || true
  IFS= read -r week_pct || true
} < <(
  printf '%s' "$input" | jq -r '
    def active_prefix:
      ((.model.id // .model.display_name // "") | ascii_downcase) as $m |
      if ($m | test("gemini")) then "gemini"
      elif ($m | test("claude|anthropic|gpt|openai|3p")) then "3p"
      else "" end;

    def pick_used_pct($win_re):
      (active_prefix) as $pref |
      (.quota // {} | to_entries | map(
        select((.value | type == "object") and ((.value.disabled // false) | not) and (.value.remaining_fraction != null))
      )) as $entries |
      (
        (if $pref != "" then
          ($entries | map(select((.key | ascii_downcase | startswith($pref)) and (.key | ascii_downcase | test($win_re)))) | first)
        else null end)
        //
        ($entries | map(select(.key | ascii_downcase | test($win_re))) | first)
      ) as $hit |
      if $hit != null then
        ((1 - $hit.value.remaining_fraction) * 100 | if . < 0 then 0 elif . > 100 then 100 else . end)
      else
        null
      end;

    def calc_ctx_used:
      (.context_window // {}) as $cw |
      (if ($cw.current_usage | type == "object") then
        (($cw.current_usage.input_tokens // 0) + ($cw.current_usage.cache_creation_input_tokens // 0) + ($cw.current_usage.cache_read_input_tokens // 0))
       else 0 end) as $cur |
      if $cur > 0 then $cur
      elif (($cw.used_percentage // 0) > 0 and ($cw.context_window_size // 0) > 0) then
        (($cw.used_percentage * $cw.context_window_size / 100) | floor)
      elif ((($cw.total_input_tokens // 0) + ($cw.total_output_tokens // 0)) > 0) then
        (($cw.total_input_tokens // 0) + ($cw.total_output_tokens // 0))
      else 0 end;

    (.model.display_name // .model.id // "Antigravity"),
    (.workspace.current_dir // .cwd // ""),
    (.vcs.branch // ""),
    (calc_ctx_used | tostring),
    ((.context_window.context_window_size // 0) | tostring),
    ((pick_used_pct("5h|5[-_]?hour|five[-_]?hour") // .rate_limits.five_hour.used_percentage // "") | tostring),
    ((pick_used_pct("week|7d|seven[-_]?day") // .rate_limits.seven_day.used_percentage // "") | tostring)
  ' 2>/dev/null || printf 'Antigravity\n\n\n0\n0\n\n\n'
)

model="${model:-Antigravity}"
ctx_used="${ctx_used:-0}"
ctx_size="${ctx_size:-0}"

fmt_tokens() {
  LC_NUMERIC=C awk -v n="${1:-0}" 'BEGIN{
    if (n >= 1000000) printf "%.1fM", n / 1000000;
    else if (n >= 1000) printf "%.1fK", n / 1000;
    else printf "%d", n;
  }'
}

fmt_size() {
  LC_NUMERIC=C awk -v n="${1:-0}" 'BEGIN{
    if (n == 1048576) printf "1M";
    else if (n == 2097152) printf "2M";
    else if (n == 131072) printf "128K";
    else if (n == 262144) printf "256K";
    else if (n >= 1000000) {
      m = n / 1000000;
      if (m == int(m)) printf "%dM", m;
      else printf "%.1fM", m;
    } else if (n >= 1000) {
      k = n / 1000;
      if (k == int(k)) printf "%dK", k;
      else printf "%.0fK", k;
    } else printf "%d", n;
  }'
}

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

pct_color() {
  local p_int
  p_int=$(LC_NUMERIC=C awk -v p="$1" 'BEGIN{printf "%d", p+0.5}')
  if [ "$p_int" -ge 85 ]; then
    printf '\033[31m' # Red
  elif [ "$p_int" -ge 65 ]; then
    printf '\033[33m' # Yellow
  else
    printf '\033[32m' # Green
  fi
}

GREEN='\033[32m'
DIM='\033[2m'
RESET='\033[0m'

line="${GREEN}${model}"
[ -n "$dir" ] && line="${line} | ${dir##*/}"

branch="$vcs_branch"
if [ -z "$branch" ] && [ -n "$dir" ]; then
  branch=$(git --no-optional-locks -C "$dir" symbolic-ref --short -q HEAD 2>/dev/null || git --no-optional-locks -C "$dir" rev-parse --short HEAD 2>/dev/null || true)
fi
if [ -n "$branch" ]; then
  [ "${#branch}" -gt 12 ] && branch="${branch:0:11}…"
  line="${line} | ${branch}"
fi

# Session context tokens used
ctx_fmt="$(fmt_tokens "$ctx_used")"
if [ -n "$ctx_size" ] && [ "$ctx_size" -gt 0 ] 2>/dev/null; then
  line="${line} | Ctx ${ctx_fmt}/$(fmt_size "$ctx_size")"
else
  line="${line} | Ctx ${ctx_fmt}"
fi

# 5-hour limit percent used
if [ -n "$five_pct" ]; then
  five_round=$(LC_NUMERIC=C awk -v p="$five_pct" 'BEGIN{printf "%.0f", p}')
  c=$(pct_color "$five_pct")
  line="${line} ${GREEN}| ${c}5h $(bar "$five_pct") ${five_round}%"
else
  line="${line} ${GREEN}| ${DIM}5h --${RESET}${GREEN}"
fi

# Weekly limit percent used
if [ -n "$week_pct" ]; then
  week_round=$(LC_NUMERIC=C awk -v p="$week_pct" 'BEGIN{printf "%.0f", p}')
  c=$(pct_color "$week_pct")
  line="${line} ${GREEN}| ${c}Week $(bar "$week_pct") ${week_round}%"
else
  line="${line} ${GREEN}| ${DIM}Week --${RESET}${GREEN}"
fi

printf '%b%b' "$line" "$RESET"
