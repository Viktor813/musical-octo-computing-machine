#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
mkdir -p results
export LC_ALL=C
TIMEFORMAT='%R'
printf 'run,playbook,real_seconds
' > results/timings.csv
for run in 1 2 3; do
  for playbook in with-facts without-facts; do
    log="results/${playbook}-${run}.log"
    duration="results/${playbook}-${run}.time"
    printf '
Запуск %s: %s.yml
' "$run" "$playbook"
    if { time ansible-playbook "${playbook}.yml" -i inventory.ini --limit web1 "$@" > "$log" 2>&1; } 2> "$duration"; then
      elapsed=$(tail -n 1 "$duration")
      printf '%s,%s,%s
' "$run" "$playbook" "$elapsed" >> results/timings.csv
      printf 'real: %s s; лог: %s
' "$elapsed" "$log"
    else
      cat "$log" >&2
      cat "$duration" >&2
      printf 'Измерение прервано: неуспешный запуск не включается в сравнение.
' >&2
      exit 1
    fi
  done
done
python3 scripts/summarize.py results/timings.csv
