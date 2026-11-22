-- The JOIN runtime filter keeps the rows that a JOIN of an integer key with a Bool key keeps without it.

SET allow_suspicious_low_cardinality_types = 1, query_plan_join_swap_table = 0, join_use_nulls = 0, explain_query_plan_default = 'legacy', query_plan_optimize_join_order_randomize = 0;

CREATE TABLE t_bool (k Nullable(Bool)) ENGINE = Memory;
INSERT INTO t_bool VALUES (false), (true), (NULL);
CREATE TABLE t_int (k UInt8) ENGINE = Memory;
INSERT INTO t_int VALUES (0), (1), (2), (255);

SELECT 'anti rf', count() FROM t_int LEFT ANTI JOIN t_bool ON t_int.k = t_bool.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0;
SELECT 'anti rf built', countIf(explain LIKE '%BuildRuntimeFilter%') > 0, countIf(position(explain, '__applyFilter(') > 0) > 0 FROM (EXPLAIN actions = 1 SELECT count() FROM t_int LEFT ANTI JOIN t_bool ON t_int.k = t_bool.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0);
SELECT 'anti', count() FROM t_int LEFT ANTI JOIN t_bool ON t_int.k = t_bool.k SETTINGS enable_join_runtime_filters = 0;
SELECT 'named anti rf', count() FROM (SELECT CAST((k, 1), 'Tuple(x UInt8, y UInt8)') AS k FROM t_int) a LEFT ANTI JOIN (SELECT tuple(k, 1) AS k FROM t_bool) b ON a.k = b.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0;
SELECT 'named anti rf built', countIf(explain LIKE '%BuildRuntimeFilter%') > 0, countIf(position(explain, '__applyFilter(') > 0) > 0 FROM (EXPLAIN actions = 1 SELECT count() FROM (SELECT CAST((k, 1), 'Tuple(x UInt8, y UInt8)') AS k FROM t_int) a LEFT ANTI JOIN (SELECT tuple(k, 1) AS k FROM t_bool) b ON a.k = b.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0);
SELECT 'empty array anti rf', count() FROM (SELECT ([], k) AS k FROM t_int) a LEFT ANTI JOIN (SELECT (CAST([], 'Array(Array(UInt8))'), k) AS k FROM t_bool) b ON a.k = b.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0;
SELECT 'empty array anti rf built', countIf(explain LIKE '%BuildRuntimeFilter%') > 0, countIf(position(explain, '__applyFilter(') > 0) > 0 FROM (EXPLAIN actions = 1 SELECT count() FROM (SELECT ([], k) AS k FROM t_int) a LEFT ANTI JOIN (SELECT (CAST([], 'Array(Array(UInt8))'), k) AS k FROM t_bool) b ON a.k = b.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0);

CREATE TABLE t_bool_plain (k Bool) ENGINE = Memory;
INSERT INTO t_bool_plain VALUES (false), (true);
SELECT 'plain anti rf', count() FROM t_int LEFT ANTI JOIN t_bool_plain ON t_int.k = t_bool_plain.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0;
SELECT 'plain anti rf built', countIf(explain LIKE '%BuildRuntimeFilter%') > 0, countIf(position(explain, '__applyFilter(') > 0) > 0 FROM (EXPLAIN actions = 1 SELECT count() FROM t_int LEFT ANTI JOIN t_bool_plain ON t_int.k = t_bool_plain.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0);
SELECT 'nullable anti rf', count() FROM (SELECT toNullable(k) AS k FROM t_int) a LEFT ANTI JOIN t_bool b ON a.k = b.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0;
SELECT 'lc anti rf', count() FROM (SELECT toLowCardinality(k) AS k FROM t_int) a LEFT ANTI JOIN (SELECT CAST(k, 'LowCardinality(Bool)') AS k FROM t_bool_plain) b ON a.k = b.k SETTINGS enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0;
SELECT 'right anti rf', count() FROM t_bool_plain RIGHT ANTI JOIN t_int ON t_bool_plain.k = t_int.k SETTINGS query_plan_join_swap_table = 1, query_plan_optimize_join_order_limit = 10, enable_join_runtime_filters = 1, join_runtime_filter_min_probe_rows = 0;
