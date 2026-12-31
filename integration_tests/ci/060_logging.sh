#!/usr/bin/env bash
# Area logging: macros/logging.
# Logging is switched on per invocation with --vars. The invocations that check
# a result run with no environment listed, so that checking writes no rows, but
# with the same schema so that the checks find the tables.
set -euo pipefail
cd "$(dirname "$0")/.."

target="$1"
DBT_ARGS=(--target "$target" --profiles-dir . --project-dir .)
unset DBT_PLAINSIGHT_EXTERNAL_RUN_ID
out="$(mktemp)"
trap 'rm -f "$out"' EXIT

# The version in the macro must equal the version of the package.
package_version="$(sed -n "s/^version: *'\{0,1\}\([^']*\)'\{0,1\} *$/\1/p" ../dbt_project.yml)"
macro_version="$(sed -n '/macro _package_version/,/endmacro/p' ../macros/logging/_settings.sql | sed -n "s/.*return('\([^']*\)').*/\1/p")"
if [ -z "$package_version" ] || [ "$package_version" != "$macro_version" ]; then
    echo "version in dbt_project.yml ('$package_version') differs from _package_version ('$macro_version')"
    exit 1
fi

fixture=(--select "path:models/logging/fixture path:seeds/logging path:tests/logging/fixture")

# on <schema> [mode] [more vars]: logging switched on for this target
on()  { echo "{dbt_plainsight_log_environments: [$target], dbt_plainsight_log_schema: $1, dbt_plainsight_log_mode: ${2:-run_end}${3:+, $3}}"; }
# check <schema> <directory>: run the checks of one directory without writing rows
check() {
    ${DBT:-dbt} test "${DBT_ARGS[@]}" --select "path:tests/logging/checks/$2" \
        --vars "{dbt_plainsight_log_environments: [], dbt_plainsight_log_schema: $1}"
}

${DBT:-dbt} run-operation logging__reset "${DBT_ARGS[@]}" \
    --args '{schemas: [it_log_run_end, it_log_hooks, it_log_change, it_log_off, it_log_compile, it_log_ext, it_log_mode]}'

# (a) mode run_end: the fixture build fails on purpose
if ${DBT:-dbt} build "${DBT_ARGS[@]}" "${fixture[@]}" --vars "$(on it_log_run_end)"; then
    echo "expected the fixture build to fail"; exit 1
fi
check it_log_run_end run_end_once

# (b) mode hooks, another schema
if ${DBT:-dbt} build "${DBT_ARGS[@]}" "${fixture[@]}" --vars "$(on it_log_hooks hooks)"; then
    echo "expected the fixture build to fail"; exit 1
fi
check it_log_hooks hooks

# (c) a second run into the schema of (a)
if ${DBT:-dbt} build "${DBT_ARGS[@]}" "${fixture[@]}" --vars "$(on it_log_run_end)"; then
    echo "expected the fixture build to fail"; exit 1
fi
check it_log_run_end run_end_twice

# (d) an attribute of a node changes between two runs
${DBT:-dbt} run "${DBT_ARGS[@]}" --select path:models/logging/changing --vars "$(on it_log_change run_end 'logging_tag: tag_one')"
sleep 1
${DBT:-dbt} run "${DBT_ARGS[@]}" --select path:models/logging/changing --vars "$(on it_log_change run_end 'logging_tag: tag_two')"
check it_log_change change

# (e) environment not listed: nothing is created, one line says so
${DBT:-dbt} run "${DBT_ARGS[@]}" --select path:models/logging/changing \
    --vars "{dbt_plainsight_log_environments: [not_this_one], dbt_plainsight_log_schema: it_log_off}" | tee "$out"
grep -q "logging is off for environment '$target'" "$out"
check it_log_off absent

# (f) dbt compile writes nothing even when logging is on
${DBT:-dbt} compile "${DBT_ARGS[@]}" "${fixture[@]}" --vars "$(on it_log_compile)"
check it_log_compile absent

# (g) an external run id is stored
${DBT:-dbt} seed "${DBT_ARGS[@]}" --select path:seeds/logging --vars "$(on it_log_ext run_end 'dbt_plainsight_external_run_id: ext-run-42')"
check it_log_ext ext

# (h) an invalid mode stops dbt with a compiler error
if ${DBT:-dbt} run "${DBT_ARGS[@]}" --select path:models/logging/changing --vars "$(on it_log_mode bogus)" > "$out" 2>&1; then
    echo "expected an invalid log mode to stop dbt"; exit 1
fi
grep -q "dbt_plainsight_log_mode must be" "$out"
check it_log_mode absent
