#!/usr/bin/env bash

# An `ALTER` whose expression reads the column `n.a` of a flattened `Nested` structure `n` requires `SELECT` on it, and
# `REVOKE SELECT(n)` applies to it, the same as for a `SELECT` of `n.a`.
# `REVOKE SELECT(tup)` applies to `tup.a` in the same way.

CUR_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../shell_config.sh
. "$CUR_DIR"/../shell_config.sh

db="$CLICKHOUSE_DATABASE"
user_revoke="u_06506_revoke_${db}"
user_full="u_06506_full_${db}"

$CLICKHOUSE_CLIENT --flatten_nested 1 -m -q "
CREATE TABLE t (id UInt64, d DateTime, v UInt64, n Nested(a String, b UInt64), tup Tuple(a String)) ENGINE = MergeTree ORDER BY (id, n.b[1]);
INSERT INTO t VALUES (1, '2100-01-01 00:00:00', 0, ['x', 'y'], [1, 2], tuple('z'));
DROP USER IF EXISTS $user_revoke, $user_full;
CREATE USER $user_revoke, $user_full;
GRANT SELECT, ALTER ADD COLUMN, ALTER MODIFY COLUMN, ALTER UPDATE, ALTER DELETE, ALTER TTL, ALTER SAMPLE BY ON $db.t TO $user_revoke, $user_full;
REVOKE SELECT(n, tup) ON $db.t FROM $user_revoke;
"

# Runs the statement as the user and prints whether it was allowed. Any error but `ACCESS_DENIED` is printed in full.
check()
{
    local out
    if out=$($CLICKHOUSE_CLIENT --user "$1" --mutations_sync 2 -q "$2" 2>&1); then
        echo "ok      $2"
    elif echo "$out" | grep -q 'ACCESS_DENIED'; then
        echo "denied  $2"
    else
        echo "$2: $out"
    fi
}

statements=(
    "ALTER TABLE t ADD COLUMN c Array(String) ALIAS n.a"
    "ALTER TABLE t ADD COLUMN e String ALIAS tup.a"
    "ALTER TABLE t MODIFY COLUMN v UInt64 DEFAULT length(n.a)"
    "ALTER TABLE t UPDATE v = length(n.a) WHERE 1"
    "ALTER TABLE t MODIFY TTL d + toIntervalDay(length(n.a))"
    "ALTER TABLE t MODIFY SAMPLE BY n.b[1]"
    "ALTER TABLE t DELETE WHERE has(n.a, 'x')"
)

echo "-- REVOKE SELECT(n, tup)"
for statement in "${statements[@]}"; do check "$user_revoke" "$statement"; done

# The same grants without the revoke, so no other grant was missing above.
echo "-- no revoke"
for statement in "${statements[@]}"; do check "$user_full" "$statement"; done

$CLICKHOUSE_CLIENT -m -q "
DROP TABLE t;
DROP USER $user_revoke, $user_full;
"
