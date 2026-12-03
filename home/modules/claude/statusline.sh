# Claude Code status line. Reads the session JSON on stdin.
# Line 1: [model effort] | cwd @ host | git:(branch*)
# Line 2: Context / Session (5h) / Weekly (7d) bars, plus any per-model weekly window.

input=$(cat)

R=$'\033[0m' DIM=$'\033[2m' CYAN=$'\033[36m' YEL=$'\033[33m' MAG=$'\033[35m'
GRN=$'\033[32m' RED=$'\033[31m'

j() { jq -r "$1 // empty" <<<"$input"; }

model=$(j '.model.display_name')
effort=$(j '.effort.level')
cwd=$(j '.workspace.current_dir // .cwd')
host=$(uname -n)
host=${host%%.*}

# ---- line 1 ----
label="$model${effort:+ $effort}"
short_cwd=$cwd
[[ $cwd == "$HOME"* ]] && short_cwd="~${cwd#"$HOME"}"
line1="${CYAN}[${label}]${R} ${DIM}|${R} ${YEL}${short_cwd}${R} ${DIM}@${R} ${YEL}${host}${R}"

if branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null ||
  git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null); then
  dirty=""
  [ -n "$(git -C "$cwd" --no-optional-locks status --porcelain 2>/dev/null | head -1)" ] && dirty="*"
  line1+=" ${DIM}|${R} ${MAG}git:(${R}${CYAN}${branch}${dirty}${R}${MAG})${R}"
fi

# ---- line 2 ----
# bar <pct> <color>: 10-cell bar
bar() {
  local p=$1 c=$2 n i s=""
  n=$(((p + 5) / 10))
  ((n > 10)) && n=10
  for ((i = 0; i < 10; i++)); do
    if ((i < n)); then s+="█"; else s+="░"; fi
  done
  printf '%s%s%s' "$c" "$s" "$R"
}

# Green below 50%, yellow below 80%, red from 80%.
level_color() {
  if (($1 >= 80)); then printf '%s' "$RED"
  elif (($1 >= 50)); then printf '%s' "$YEL"
  else printf '%s' "$GRN"; fi
}

# until <epoch>: "2d 4h", "1h 30m", "12m"
until_reset() {
  local s=$(($1 - $(date +%s)))
  ((s < 0)) && s=0
  local d=$((s / 86400)) h=$((s % 86400 / 3600)) m=$((s % 3600 / 60))
  if ((d > 0)); then printf '%dd %dh' "$d" "$h"
  elif ((h > 0)); then printf '%dh %dm' "$h" "$m"
  else printf '%dm' "$m"; fi
}

# segment <label> <pct> [resets_at]
segment() {
  local p=${2%%.*} c out
  c=$(level_color "$p")
  out="${DIM}$1${R} $(bar "$p" "$c") ${c}${p}%${R}"
  [ -n "${3:-}" ] && out+=" ${DIM}($(until_reset "${3%%.*}"))${R}"
  printf '%s' "$out"
}

sep=" ${DIM}│${R} "
parts=()

ctx=$(j '.context_window.used_percentage')
parts+=("$(segment Context "${ctx:-0}")")

# Rate-limit windows (Pro/Max/Ultra only, after the first API response).
while IFS=$'\t' read -r key pct reset; do
  [ -z "$key" ] && continue
  case $key in
  five_hour) name=Session ;;
  seven_day) name=Weekly ;;
  seven_day_*) name=${key#seven_day_} && name="$(tr '[:lower:]' '[:upper:]' <<<"${name:0:1}")${name:1}" ;;
  *) continue ;;
  esac
  parts+=("$(segment "$name" "$pct" "$reset")")
done < <(jq -r '
  .rate_limits // {} | to_entries
  | map(select(.value | type == "object" and .used_percentage != null))
  | sort_by(if .key == "five_hour" then 0 elif .key == "seven_day" then 1 else 2 end)
  | .[] | [.key, .value.used_percentage, (.value.resets_at // "")] | @tsv' <<<"$input")

line2=""
for i in "${!parts[@]}"; do
  ((i > 0)) && line2+="$sep"
  line2+="${parts[$i]}"
done

printf '%s\n%s\n' "$line1" "$line2"
