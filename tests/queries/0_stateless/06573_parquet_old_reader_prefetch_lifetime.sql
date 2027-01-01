-- Tags: no-fasttest
-- - no-fasttest: needs Parquet and S3

-- The old Parquet reader with one parsing thread prefetches the next row group in its own thread pool, and waits for that
-- pool before the `ReadBuffer` is destroyed.

INSERT INTO FUNCTION file(currentDatabase() || '_prefetch_lifetime.parquet', Parquet)
SELECT number AS n, randomPrintableASCII(1000) AS s FROM numbers(20000)
SETTINGS engine_file_truncate_on_insert = 1, max_threads = 1, max_insert_threads = 1, max_block_size = 5000,
    min_insert_block_size_rows = 5000, min_insert_block_size_bytes = 0, output_format_parquet_row_group_size = 5000,
    output_format_parquet_compression_method = 'none', output_format_parquet_parallel_encoding = 0;

SELECT num_row_groups FROM file(currentDatabase() || '_prefetch_lifetime.parquet', ParquetMetadata);

-- `pread` and `read` use different adapters between Arrow and the `ReadBuffer`.
SELECT count(), sum(length(s)) FROM file(currentDatabase() || '_prefetch_lifetime.parquet', Parquet, 'n UInt64, s String')
SETTINGS input_format_parquet_use_native_reader_v3 = 0, max_parsing_threads = 1, max_download_threads = 4,
    input_format_parquet_enable_row_group_prefetch = 1, storage_file_read_method = 'pread', use_cache_for_count_from_files = 0,
    log_comment = '06573_old_reader_pread';

SELECT count(), sum(length(s)) FROM file(currentDatabase() || '_prefetch_lifetime.parquet', Parquet, 'n UInt64, s String')
SETTINGS input_format_parquet_use_native_reader_v3 = 0, max_parsing_threads = 1, max_download_threads = 4,
    input_format_parquet_enable_row_group_prefetch = 1, storage_file_read_method = 'read', use_cache_for_count_from_files = 0,
    log_comment = '06573_old_reader_read';

SYSTEM FLUSH LOGS query_log;

-- A read in a thread pool outside of the query is not counted for the query.
SELECT log_comment, max(ProfileEvents['ReadBufferFromFileDescriptorReadBytes']) >= 15000000
FROM system.query_log
WHERE event_date >= yesterday() AND current_database = currentDatabase()
    AND type = 'QueryFinish' AND log_comment IN ('06573_old_reader_pread', '06573_old_reader_read')
GROUP BY log_comment
ORDER BY log_comment;

INSERT INTO FUNCTION s3(s3_conn, filename = currentDatabase() || '_prefetch_lifetime.parquet', format = Parquet, structure = 'n UInt64, s String')
SELECT number AS n, randomPrintableASCII(1000) AS s FROM numbers(20000)
SETTINGS s3_truncate_on_insert = 1, max_threads = 1, max_insert_threads = 1, max_block_size = 5000,
    min_insert_block_size_rows = 5000, min_insert_block_size_bytes = 0, output_format_parquet_row_group_size = 5000,
    output_format_parquet_compression_method = 'none', output_format_parquet_parallel_encoding = 0;

-- The query stops after the first row group. The request limit makes the prefetch of the second one slow.
SELECT n, length(s)
FROM s3(s3_conn, filename = currentDatabase() || '_prefetch_lifetime.parquet', format = Parquet, structure = 'n UInt64, s String')
LIMIT 1
SETTINGS input_format_parquet_use_native_reader_v3 = 0, max_parsing_threads = 1, max_download_threads = 4,
    input_format_parquet_enable_row_group_prefetch = 1, filesystem_cache_name = 'cache_for_readbigat', enable_filesystem_cache = 1,
    s3_max_get_rps = 1, s3_max_get_burst = 1;

-- Time for a read that outlives the query to touch the destroyed buffer.
SELECT sleep(3) FORMAT Null;
SELECT 'alive';
