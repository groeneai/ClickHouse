-- A constant from the left side of a JOIN stays `ColumnConst` in a chunk that is squashed alone and becomes full in merged chunks.
-- With LIMIT >= 1500 the sorting compares each chunk with a threshold row that is saved from an earlier chunk.

SET max_threads = 1, max_block_size = 65409, min_joined_block_size_rows = 65409, min_joined_block_size_bytes = 524288;
SET query_plan_join_swap_table = 'false';

SELECT 'full threshold, const chunk';
SELECT count(), min(k), max(k), any(c) FROM
(
    SELECT c, k
    FROM (SELECT 'a' AS c, number AS k FROM numbers(1000000) WHERE number % 100 = 0 OR number >= 400000) AS l
    LEFT JOIN (SELECT number AS id FROM numbers(10)) AS r ON l.k = r.id
    ORDER BY c, k
    LIMIT 2000
);

SELECT 'const threshold, full chunk';
SELECT count(), min(k), max(k), any(c) FROM
(
    SELECT c, k
    FROM (SELECT 'a' AS c, number AS k FROM numbers(1000000) WHERE number < 200000 OR number % 100 = 0) AS l
    LEFT JOIN (SELECT number AS id FROM numbers(10)) AS r ON l.k = r.id
    ORDER BY c, k DESC
    LIMIT 2000
);

SELECT 'the same with Float64';
SELECT count(), min(k), max(k), any(c) FROM
(
    SELECT c, k
    FROM (SELECT toFloat64(5) AS c, number AS k FROM numbers(1000000) WHERE number < 200000 OR number % 100 = 0) AS l
    LEFT JOIN (SELECT number AS id FROM numbers(10)) AS r ON l.k = r.id
    ORDER BY c, k DESC
    LIMIT 2000
);

SELECT 'const second key, ties in the first';
SELECT count(), sum(m), max(m), any(c) FROM
(
    SELECT c, m
    FROM (SELECT 'a' AS c, number AS k, number % 1000 AS m FROM numbers(1000000)) AS l
    LEFT JOIN (SELECT number AS id FROM numbers(10)) AS r ON l.k = r.id
    ORDER BY m, c
    LIMIT 2000
);
