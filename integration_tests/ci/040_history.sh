#!/usr/bin/env bash
# Area history: dimension_history, fact lookups with as_of, test history_consistent.
set -euo pipefail
cd "$(dirname "$0")/.."

DBT_ARGS=(--target "$1" --profiles-dir . --project-dir .)
area=history

${DBT:-dbt} seed     "${DBT_ARGS[@]}" --select "path:seeds/$area"
${DBT:-dbt} snapshot "${DBT_ARGS[@]}" --select "path:snapshots/$area"
${DBT:-dbt} run      "${DBT_ARGS[@]}" --select "path:models/$area"
${DBT:-dbt} test     "${DBT_ARGS[@]}" --select "path:models/$area" "path:tests/$area"
