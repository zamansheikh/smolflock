#!/usr/bin/env bash
# Measure the same workload with 1, 2, 3, ... lent phones (issue #13).
#
# The computer running this script only hands out work. Each phone must be
# lent by hand between phases, so the script stops and asks you to lend the
# next phone, and to note the battery level before and after each phase.
# Every run gets its own result file, log file and one line in summary.jsonl.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: tools/bench-phones.sh --phones "Pixel 6, Pixel 6" \
         --model "Qwen3.5 0.8B Q4_K_M" --texts 'texts/*.txt' [options]

Runs the same summarize workload three times with one phone, then with two,
and so on, cooling down between runs. Per run it writes the results file
and the full report log, and appends one JSON line to <out>/summary.jsonl.
At the end it prints a markdown table (also saved as <out>/summary.md)
with every run and the median time per phone count.

Required:
  --phones LIST   The phones, comma separated, all of similar speed and
                  running the same model. Its length sets the default
                  --counts, so list every phone you will lend.
  --model NAME    Model and quantization on every phone.

Options:
  --texts GLOB    Text files for the workload (default: texts/*.txt).
                  Use the same 40 or more texts for every count.
  --counts LIST   Phone counts to test (default: 1,2,...,number of phones).
  --repeats N     Runs per count (default: 3).
  --cooldown SEC  Rest between runs, for the phones to cool down
                  (default: 60; 0 means no rest).
  --out DIR       Where reports and summaries go (default: bench-results).
  --smolflock CMD Command to run (default: smolflock). May be a quoted
                  string such as "dart run smolflock".
  --allow-fewer   Allow fewer than 40 text files.
  --dry-run       Print the commands and write summary lines, but do not
                  ask for phones, sleep, or need smolflock installed.
  -h, --help      Show this text.
EOF
}

die() {
  printf 'bench-phones: %s\n' "$*" >&2
  exit 2
}

json_escape() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\n'/\\n}
  s=${s//$'\r'/\\r}
  s=${s//$'\t'/\\t}
  printf '%s' "$s"
}

# Prints the value as a JSON number, or null when empty.
json_num() {
  if [ -z "$1" ]; then
    printf 'null'
  else
    printf '%s' "$1"
  fi
}

# Median of space-separated numbers, or empty when there are none.
median() {
  local sorted count middle value i
  sorted=$(printf '%s\n' "$@" | sort -n)
  count=$(printf '%s\n' "$sorted" | grep -c . || true)
  [ "$count" -gt 0 ] || return 0
  middle=$(( (count - 1) / 2 ))
  i=0
  for value in $sorted; do
    if [ "$i" -eq "$middle" ]; then
      printf '%s' "$value"
      return 0
    fi
    i=$((i + 1))
  done
}

# Asks on stderr (so stdout stays usable) and reads one line, unless dry.
ask() {
  local prompt=$1
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '%s' '' > /dev/null
    return 0
  fi
  printf '%s' "$prompt" >&2
  IFS= read -r ANSWER || true
}

PHONES=''
MODEL=''
TEXTS='texts/*.txt'
COUNTS=''
REPEATS=3
COOLDOWN=60
OUT='bench-results'
SMOLFLOCK='smolflock'
ALLOW_FEWER=0
DRY_RUN=0

while [ $# -gt 0 ]; do
  case $1 in
    --phones) [ $# -ge 2 ] || die '--phones needs a value.'; PHONES=$2; shift 2 ;;
    --model) [ $# -ge 2 ] || die '--model needs a value.'; MODEL=$2; shift 2 ;;
    --texts) [ $# -ge 2 ] || die '--texts needs a value.'; TEXTS=$2; shift 2 ;;
    --counts) [ $# -ge 2 ] || die '--counts needs a value.'; COUNTS=$2; shift 2 ;;
    --repeats) [ $# -ge 2 ] || die '--repeats needs a value.'; REPEATS=$2; shift 2 ;;
    --cooldown) [ $# -ge 2 ] || die '--cooldown needs a value.'; COOLDOWN=$2; shift 2 ;;
    --out) [ $# -ge 2 ] || die '--out needs a value.'; OUT=$2; shift 2 ;;
    --smolflock) [ $# -ge 2 ] || die '--smolflock needs a value.'; SMOLFLOCK=$2; shift 2 ;;
    --allow-fewer) ALLOW_FEWER=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
done

[ -n "$PHONES" ] || die 'Give --phones, such as "Pixel 6, Pixel 6".'
[ -n "$MODEL" ] || die 'Give --model, such as "Qwen3.5 0.8B Q4_K_M".'
case $REPEATS in ''|*[!0-9]*) die "--repeats must be a number, got: $REPEATS" ;; esac
[ "$REPEATS" -ge 1 ] || die '--repeats must be at least 1.'
case $COOLDOWN in ''|*[!0-9]*) die "--cooldown must be a number, got: $COOLDOWN" ;; esac

PHONE_COUNT=$(printf '%s' "$PHONES" | awk -F, '{print NF}')
[ "$PHONE_COUNT" -ge 1 ] || die '--phones lists no phones.'

if [ -z "$COUNTS" ]; then
  COUNTS=$(seq 1 "$PHONE_COUNT" | paste -sd, -)
fi
OLD_IFS=$IFS
IFS=,
# Intentional word splitting: COUNTS is a comma separated list.
# shellcheck disable=SC2086
set -- $COUNTS
IFS=$OLD_IFS
COUNT_LIST=("$@")
for count in "${COUNT_LIST[@]}"; do
  case $count in ''|*[!0-9]*) die "--counts must be numbers, got: $count" ;; esac
  [ "$count" -ge 1 ] || die "--counts must be at least 1, got: $count"
  [ "$count" -le "$PHONE_COUNT" ] \
    || die "cannot test $count phones with only $PHONE_COUNT listed in --phones"
done

shopt -s nullglob
# Intentional word splitting: TEXTS is a glob the caller quoted.
# shellcheck disable=SC2086
FILES=($TEXTS)
shopt -u nullglob
[ "${#FILES[@]}" -gt 0 ] || die "no files match --texts '$TEXTS'"
if [ "${#FILES[@]}" -lt 40 ] && [ "$ALLOW_FEWER" -eq 0 ]; then
  die "only ${#FILES[@]} texts match '$TEXTS'; the measurement needs the same 40 or more texts for every run (or pass --allow-fewer)"
fi

mkdir -p "$OUT"
SUMMARY="$OUT/summary.jsonl"
STATUS=0

# Per-count results for the final table.
TABLE_COUNTS=()
TABLE_MEDIANS=()
TABLE_RUNS=()

# Splits the --smolflock string (for example "dart run smolflock").
read -ra SMOL_PARTS <<< "$SMOLFLOCK"

for count in "${COUNT_LIST[@]}"; do
  ANSWER=''
  ask "Lend exactly $count phone(s), each with the same model, then press Enter: "
  ANSWER=''
  ask "Battery % before, comma separated for $count phone(s) (Enter to skip): "
  BATTERY_BEFORE=$ANSWER

  # One run's parsed numbers at a time; battery_after is only known at the
  # end of the phase, so the summary lines are written then.
  RUN_ELAPSED=()
  RUN_WALL=()
  RUN_RC=()
  RUN_JOBS=()
  RUN_PASSED=()
  RUN_FLAGGED=()
  RUN_FAILED=()
  RUN_COMMANDS=()

  repeat=1
  while [ "$repeat" -le "$REPEATS" ]; do
    RESULT="$OUT/count${count}-run${repeat}.jsonl"
    LOG="$OUT/count${count}-run${repeat}.log"
    COMMAND=("${SMOL_PARTS[@]}" run summarize "${FILES[@]}" \
      --param sentences=2 --out "$RESULT")
    COMMAND_TEXT=$(printf '%q ' "${COMMAND[@]}")
    RUN_COMMANDS+=("$COMMAND_TEXT")

    if [ "$DRY_RUN" -eq 1 ]; then
      printf '+ %s\n' "$COMMAND_TEXT"
    else
      printf 'Run %s of %s with %s phone(s)...\n' "$repeat" "$REPEATS" "$count" >&2
      START=$(date +%s)
      RC=0
      "${COMMAND[@]}" > "$LOG.stdout" 2> "$LOG" || RC=$?
      END=$(date +%s)
      cat "$LOG" >&2
      if [ "$RC" -ne 0 ]; then
        STATUS=1
        printf 'bench-phones: run failed with exit code %s (see %s)\n' "$RC" "$LOG" >&2
      fi
      # A phone that was not found would make more phones look useless.
      FOUND=$(sed -n 's/^Devices: //p' "$LOG" | head -n 1)
      FOUND_COUNT=$(printf '%s' "$FOUND" | awk -F', ' '{print NF}')
      [ "${FOUND_COUNT:-0}" -eq "$count" ] \
        || die "expected $count phone(s), but the run used: ${FOUND:-none}. Lend them all and start again with --counts (see $LOG)"
      JOBS=$(grep -Eo '[0-9]+ jobs in [0-9.]+ s' "$LOG" | head -n 1 | awk '{print $1}' || true)
      ELAPSED=$(grep -Eo '[0-9]+ jobs in [0-9.]+ s' "$LOG" | head -n 1 | awk '{print $4}' || true)
      PASSED=$(grep -Eo '[0-9]+ passed' "$LOG" | head -n 1 | awk '{print $1}' || true)
      FLAGGED=$(grep -Eo '[0-9]+ flagged' "$LOG" | head -n 1 | awk '{print $1}' || true)
      FAILED=$(grep -Eo '[0-9]+ failed' "$LOG" | head -n 1 | awk '{print $1}' || true)
      RUN_ELAPSED+=("$ELAPSED")
      RUN_WALL+=("$((END - START))")
      RUN_RC+=("$RC")
      RUN_JOBS+=("$JOBS")
      RUN_PASSED+=("$PASSED")
      RUN_FLAGGED+=("$FLAGGED")
      RUN_FAILED+=("$FAILED")
    fi

    if [ "$repeat" -lt "$REPEATS" ] && [ "$COOLDOWN" -gt 0 ] && [ "$DRY_RUN" -eq 0 ]; then
      printf 'Cooling down for %s s...\n' "$COOLDOWN" >&2
      sleep "$COOLDOWN"
    fi
    repeat=$((repeat + 1))
  done

  ANSWER=''
  ask "Battery % after, comma separated for $count phone(s) (Enter to skip): "
  BATTERY_AFTER=$ANSWER
  WHEN=$(date -u +%Y-%m-%dT%H:%M:%SZ)

  # Dry runs have no parsed numbers; keep the arrays the same length.
  if [ "$DRY_RUN" -eq 1 ]; then
    repeat=1
    while [ "$repeat" -le "$REPEATS" ]; do
      RUN_ELAPSED+=('')
      RUN_WALL+=('')
      RUN_RC+=('')
      RUN_JOBS+=('')
      RUN_PASSED+=('')
      RUN_FLAGGED+=('')
      RUN_FAILED+=('')
      repeat=$((repeat + 1))
    done
  fi

  i=0
  ELAPSED_VALUES=''
  RUNS_TEXT=''
  while [ "$i" -lt "$REPEATS" ]; do
    n=$((i + 1))
    RESULT="$OUT/count${count}-run${n}.jsonl"
    LOG="$OUT/count${count}-run${n}.log"
    printf '{"date":"%s","phones":"%s","model":"%s","count":%s,"repeat":%s,"texts":%s,"command":"%s","exit_code":%s,"elapsed_s":%s,"wall_s":%s,"jobs":%s,"passed":%s,"flagged":%s,"failed":%s,"battery_before":"%s","battery_after":"%s","log":"%s","results":"%s","dry_run":%s}\n' \
      "$WHEN" \
      "$(json_escape "$PHONES")" \
      "$(json_escape "$MODEL")" \
      "$count" "$n" "${#FILES[@]}" \
      "$(json_escape "${RUN_COMMANDS[$i]}")" \
      "$(json_num "${RUN_RC[$i]}")" \
      "$(json_num "${RUN_ELAPSED[$i]}")" \
      "$(json_num "${RUN_WALL[$i]}")" \
      "$(json_num "${RUN_JOBS[$i]}")" \
      "$(json_num "${RUN_PASSED[$i]}")" \
      "$(json_num "${RUN_FLAGGED[$i]}")" \
      "$(json_num "${RUN_FAILED[$i]}")" \
      "$(json_escape "$BATTERY_BEFORE")" \
      "$(json_escape "$BATTERY_AFTER")" \
      "$(json_escape "$LOG")" \
      "$(json_escape "$RESULT")" \
      "$([ "$DRY_RUN" -eq 1 ] && printf 'true' || printf 'false')" \
      >> "$SUMMARY"
    if [ -n "${RUN_ELAPSED[$i]}" ]; then
      ELAPSED_VALUES="$ELAPSED_VALUES ${RUN_ELAPSED[$i]}"
      RUNS_TEXT="${RUNS_TEXT:+$RUNS_TEXT, }${RUN_ELAPSED[$i]} s"
    else
      RUNS_TEXT="${RUNS_TEXT:+$RUNS_TEXT, }-"
    fi
    i=$((i + 1))
  done

  TABLE_COUNTS+=("$count")
  # Intentional word splitting: ELAPSED_VALUES is a list of numbers.
  # shellcheck disable=SC2086
  TABLE_MEDIANS+=("$(median $ELAPSED_VALUES)")
  TABLE_RUNS+=("$RUNS_TEXT")
done

{
  printf 'Phones: %s\n' "$PHONES"
  printf 'Model: %s\n' "$MODEL"
  printf 'Texts: %s file(s), same for every run\n' "${#FILES[@]}"
  printf '\n| Phones | Time for the workload (every run) | Median |\n'
  printf '|---|---|---|\n'
  i=0
  while [ "$i" -lt "${#TABLE_COUNTS[@]}" ]; do
    MEDIAN=${TABLE_MEDIANS[$i]}
    [ -n "$MEDIAN" ] && MEDIAN="$MEDIAN s"
    printf '| %s | %s | %s |\n' "${TABLE_COUNTS[$i]}" "${TABLE_RUNS[$i]}" "${MEDIAN:--}"
    i=$((i + 1))
  done
  printf '\nBattery before and after, and the full report of every run, are in %s.\n' "$SUMMARY"
} | tee "$OUT/summary.md"

exit "$STATUS"
