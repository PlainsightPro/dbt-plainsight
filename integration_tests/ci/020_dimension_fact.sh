#!/usr/bin/env bash
# Area dimension_fact: dimension, fact, date_dimension, special_members,
# dimension_key and the generic tests special_members and unknown_share.
set -euo pipefail
cd "$(dirname "$0")/.."

DBT_ARGS=(--target "$1" --profiles-dir . --project-dir .)
area=dimension_fact

${DBT:-dbt} seed "${DBT_ARGS[@]}" --select "path:seeds/$area"
${DBT:-dbt} run  "${DBT_ARGS[@]}" --select "path:models/$area"
# singular tests (tests/<area>) and the generic tests set in models/<area>
${DBT:-dbt} test "${DBT_ARGS[@]}" --select "path:tests/$area" "path:models/$area"
