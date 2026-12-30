-- Tags: no-replicated-database
-- no-replicated-database: one ALTER cannot mix MODIFY and MATERIALIZE there.

-- The access check of MODIFY SAMPLE BY must not leave the metadata from before the ALTER in the per-query cache.
SET enable_shared_storage_snapshot_in_query = 1;

DROP TABLE IF EXISTS t_modify_sample_by_metadata;

-- With ratio 1 the table keeps no serialization hints.
CREATE TABLE t_modify_sample_by_metadata (id UInt64, col Tuple(String, String), d DateTime)
ENGINE = MergeTree ORDER BY id SAMPLE BY id
SETTINGS ratio_of_defaults_for_sparse_serialization = 0.9;

INSERT INTO t_modify_sample_by_metadata VALUES (1, ('hello', 'world'), '2100-01-01 00:00:00');
INSERT INTO t_modify_sample_by_metadata VALUES (2, ('foo', 'bar'), '2100-01-01 00:00:00');

ALTER TABLE t_modify_sample_by_metadata MODIFY SAMPLE BY id, MODIFY COLUMN col String;
OPTIMIZE TABLE t_modify_sample_by_metadata FINAL;
SELECT id, col FROM t_modify_sample_by_metadata ORDER BY id;

ALTER TABLE t_modify_sample_by_metadata MODIFY SAMPLE BY id, MODIFY TTL d + INTERVAL 1 YEAR, MATERIALIZE TTL;
SELECT count() FROM t_modify_sample_by_metadata;

DROP TABLE t_modify_sample_by_metadata;
