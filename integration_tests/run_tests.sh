#!/usr/bin/env bash
# Runs every area of the integration tests against one target.
#   usage: run_tests.sh <duckdb|sqlserver>
# The dbt executable can be chosen with the DBT variable.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$#" -ne 1 ]; then
    echo "usage: $0 <target>" >&2
    exit 2
fi
target="$1"

mkdir -p target
${DBT:-dbt} deps --profiles-dir . --project-dir .

# Every ci/*.sh in name order; a failing script stops the run (set -e).
export LC_ALL=C
for script in ci/*.sh; do
    echo "=== $script ($target)"
    bash "$script" "$target"
done
