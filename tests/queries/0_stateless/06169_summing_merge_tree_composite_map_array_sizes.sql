-- A composite-key nested map of SummingMergeTree whose arrays have different sizes in one row must fail the
-- merge instead of dropping entries or reading past the shorter array.

SET optimize_on_insert = 0;

DROP TABLE IF EXISTS t_alter_short_first;
DROP TABLE IF EXISTS t_alter_short_sibling;
DROP TABLE IF EXISTS t_alter_equal;
DROP TABLE IF EXISTS t_single_key;

-- A1: a member added with a shorter DEFAULT is the first key array.
CREATE TABLE t_alter_short_first (id UInt32, `myMap.Type` Array(String), `myMap.Value` Array(UInt64)) ENGINE = SummingMergeTree ORDER BY id;
INSERT INTO t_alter_short_first VALUES (1, ['t1', 't2', 't3'], [10, 20, 30]), (1, ['u1', 'u2', 'u3'], [1, 2, 3]);
SELECT count(), sum(arraySum(`myMap.Value`)), sum(length(`myMap.Value`)) FROM t_alter_short_first;
ALTER TABLE t_alter_short_first ADD COLUMN `myMap.Key` Array(String) DEFAULT ['onlyone'] FIRST;
SELECT `myMap.Key`, `myMap.Type`, `myMap.Value` FROM t_alter_short_first ORDER BY `myMap.Type`;
OPTIMIZE TABLE t_alter_short_first FINAL; -- { serverError SIZES_OF_ARRAYS_DONT_MATCH }
SELECT count(), sum(arraySum(`myMap.Value`)), sum(length(`myMap.Value`)) FROM t_alter_short_first;

-- A2: the same member is a later key array.
CREATE TABLE t_alter_short_sibling (id UInt32, `myMap.Type` Array(String), `myMap.Value` Array(UInt64)) ENGINE = SummingMergeTree ORDER BY id;
INSERT INTO t_alter_short_sibling VALUES (1, ['t1', 't2', 't3'], [10, 20, 30]), (1, ['u1', 'u2', 'u3'], [1, 2, 3]);
ALTER TABLE t_alter_short_sibling ADD COLUMN `myMap.Key` Array(String) DEFAULT ['onlyone'];
OPTIMIZE TABLE t_alter_short_sibling FINAL; -- { serverError SIZES_OF_ARRAYS_DONT_MATCH }
SELECT count(), sum(arraySum(`myMap.Value`)) FROM t_alter_short_sibling;

-- P1: a DEFAULT of the right size still merges and sums.
CREATE TABLE t_alter_equal (id UInt32, `myMap.Type` Array(String), `myMap.Value` Array(UInt64)) ENGINE = SummingMergeTree ORDER BY id;
INSERT INTO t_alter_equal VALUES (1, ['t1', 't2', 't3'], [10, 20, 30]), (1, ['u1', 'u2', 'u3'], [1, 2, 3]);
ALTER TABLE t_alter_equal ADD COLUMN `myMap.Key` Array(String) DEFAULT ['k', 'k', 'k'] FIRST;
OPTIMIZE TABLE t_alter_equal FINAL;
SELECT * FROM t_alter_equal;

-- S1: a single-key map is summed by sumMap, which already rejects arrays of different sizes.
CREATE TABLE t_single_key (id UInt32, `myMap.ID` Array(UInt64), `myMap.Value` Array(UInt64)) ENGINE = SummingMergeTree ORDER BY id;
INSERT INTO t_single_key VALUES (1, [1, 2, 3], [10, 20, 30]), (1, [1, 2, 3], [1, 2, 3]);
ALTER TABLE t_single_key ADD COLUMN `myMap.Value2` Array(UInt64) DEFAULT [5];
OPTIMIZE TABLE t_single_key FINAL; -- { serverError BAD_ARGUMENTS }

DROP TABLE t_alter_short_first;
DROP TABLE t_alter_short_sibling;
DROP TABLE t_alter_equal;
DROP TABLE t_single_key;
