#!/usr/bin/env bash
# Area incremental: dimension_incremental and fact_incremental over several loads.
# The var incremental__load picks the state of the source: load 1 is a full
# refresh (so the script can be run again), loads 2 and 3 are normal runs, and
# load 4 is a full refresh of the state of load 3.
set -euo pipefail
cd "$(dirname "$0")/.."

DBT_ARGS=(--target "$1" --profiles-dir . --project-dir .)
area=incremental

${DBT:-dbt} seed "${DBT_ARGS[@]}" --full-refresh --select "path:seeds/$area"

for load in 1 2 3 4; do
    refresh=()
    if [ "$load" = 1 ] || [ "$load" = 4 ]; then refresh=(--full-refresh); fi
    vars="{incremental__load: $load}"
    ${DBT:-dbt} run  "${DBT_ARGS[@]}" "${refresh[@]}" --vars "$vars" --select "path:models/$area"
    ${DBT:-dbt} test "${DBT_ARGS[@]}" --vars "$vars" --select "path:tests/$area"
done
