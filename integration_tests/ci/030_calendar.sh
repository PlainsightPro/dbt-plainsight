#!/usr/bin/env bash
# Area calendar: macros/modeling/calendar.
set -euo pipefail
cd "$(dirname "$0")/.."

DBT_ARGS=(--target "$1" --profiles-dir . --project-dir .)
area=calendar

${DBT:-dbt} seed "${DBT_ARGS[@]}" --select "path:seeds/$area"
${DBT:-dbt} run  "${DBT_ARGS[@]}" --select "path:models/$area"
${DBT:-dbt} test "${DBT_ARGS[@]}" --select "path:tests/$area"
