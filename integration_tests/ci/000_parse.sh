#!/usr/bin/env bash
# Before any area: the project parses, and dbt has nothing to say about the
# macro documentation of the package. dbt 1.10 and later compare the arguments
# and types in the macros' yml files with the macros themselves and warn on a
# difference; such a warning would reach every user at every parse.
set -euo pipefail
cd "$(dirname "$0")/.."

DBT_ARGS=(--target "$1" --profiles-dir . --project-dir .)

output=$(${DBT:-dbt} parse "${DBT_ARGS[@]}" --no-partial-parse 2>&1) || { echo "$output"; exit 1; }
echo "$output" | tail -n 3

if echo "$output" | grep -E "yaml for macro"; then
    echo "The macro documentation (macros/**/*.yml) does not match the macros." >&2
    exit 1
fi
