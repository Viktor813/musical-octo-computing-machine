#!/usr/bin/env python3
import csv
import statistics
import sys
from pathlib import Path

path = Path(sys.argv[1] if len(sys.argv) > 1 else "results/timings.csv")
with path.open(newline="", encoding="utf-8") as stream:
    rows = list(csv.DictReader(stream))
print("\nИтоги: real в секундах")
for name in ("with-facts", "without-facts"):
    values = [float(row["real_seconds"]) for row in rows if row["playbook"] == name]
    if not values:
        raise SystemExit(f"Нет измерений для {name}")
    print(f"{name}: n={len(values)}; значения={values}; "
          f"медиана={statistics.median(values):.3f}; "
          f"среднее={statistics.mean(values):.3f}; "
          f"min={min(values):.3f}; max={max(values):.3f}")
print("Сравните все замеры и медианы. Три повтора — небольшая выборка; "
      "один медленный запуск не доказывает устойчивого различия.")
