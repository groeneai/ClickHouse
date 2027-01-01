#!/usr/bin/env bash
# Tags: no-fasttest
# Tag no-fasttest: `icebergLocal` needs the USE_AVRO build option.

# The column statistics of an Iceberg manifest are arrays of key-value records, and the Avro schema of the manifest
# defines these records. A record without `value` must be rejected with an exception.

CUR_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../shell_config.sh
. "$CUR_DIR"/../shell_config.sh

DIR="${CLICKHOUSE_TMP}/${CLICKHOUSE_TEST_UNIQUE_NAME}"
rm -rf "${DIR}"
trap 'rm -rf "${DIR}"' EXIT

python3 - "${DIR}" <<'PY'
import json, os, sys

def num(n):
    n <<= 1
    out = b''
    while n > 127:
        out += bytes([n & 127 | 128])
        n >>= 7
    return out + bytes([n])

def string(value):
    return num(len(value)) + value.encode()

def record(name, *fields):
    return {'type': 'record', 'name': name, 'fields': [{'name': n, 'type': t} for n, t in fields]}

def write_avro(path, metadata, schema, row):
    metadata = {**metadata, 'avro.codec': 'null', 'avro.schema': json.dumps(schema)}
    sync = b'0123456789abcdef'
    with open(path, 'wb') as f:
        f.write(b'Obj\x01' + num(len(metadata)) + b''.join(string(k) + string(v) for k, v in metadata.items()) + num(0) + sync)
        f.write(num(1) + num(len(row)) + row + sync)

def write_table(name, statistics, entry_fields, entry):
    table = os.path.abspath(sys.argv[1]) + '/' + name
    os.makedirs(table + '/metadata')
    schema = {'type': 'struct', 'schema-id': 0, 'fields': [{'id': 1, 'name': 'id', 'required': True, 'type': 'long'}]}

    data_file = record('r2', ('file_path', 'string'), ('file_format', 'string'), ('partition', record('r102')), ('record_count', 'long'),
                       ('file_size_in_bytes', 'long'), (statistics, {'type': 'array', 'items': record('kv', *entry_fields)}))
    write_avro(table + '/metadata/manifest.avro',
               {'format-version': '1', 'schema': json.dumps(schema), 'partition-spec': '[]', 'partition-spec-id': '0'},
               record('manifest_entry', ('status', 'int'), ('snapshot_id', 'long'), ('data_file', data_file)),
               num(1) + num(1) + string('/t/data/1.parquet') + string('PARQUET') + num(1) + num(1) + num(1) + entry + num(0))
    write_avro(table + '/metadata/list.avro', {'format-version': '1'},
               record('manifest_file', ('manifest_path', 'string'), ('manifest_length', 'long'), ('partition_spec_id', 'int'), ('added_snapshot_id', 'long')),
               string(table + '/metadata/manifest.avro') + num(1000) + num(0) + num(1))

    with open(table + '/metadata/v1.metadata.json', 'w') as f:
        json.dump({'format-version': 1, 'table-uuid': '284b67e9-52d4-4d13-8645-b58dd1412fb3', 'location': table,
                   'last-updated-ms': 1, 'last-column-id': 1, 'schema': schema, 'schemas': [schema], 'current-schema-id': 0, 'partition-spec': [],
                   'partition-specs': [{'spec-id': 0, 'fields': []}], 'default-spec-id': 0, 'last-partition-id': 999,
                   'sort-orders': [{'order-id': 0, 'fields': []}], 'default-sort-order-id': 0, 'current-snapshot-id': 1,
                   'snapshots': [{'snapshot-id': 1, 'timestamp-ms': 1, 'schema-id': 0, 'manifest-list': table + '/metadata/list.avro'}]}, f)

write_table('value_counts_with_value', 'value_counts', [('key', 'int'), ('value', 'long')], num(1) + num(1))
write_table('value_counts_without_value', 'value_counts', [('key', 'int')], num(1))
write_table('lower_bounds_without_value', 'lower_bounds', [('key', 'int')], num(1))
PY

# `icebergLocal` in `clickhouse local` accepts only paths inside the current directory.
cd "${DIR}" || exit 1
for table in value_counts_with_value value_counts_without_value lower_bounds_without_value
do
    echo "${table}"
    ${CLICKHOUSE_LOCAL} --query "SELECT count() FROM icebergLocal('${PWD}/${table}')" 2>&1 \
        | grep -o -m1 -E '^1$|ICEBERG_SPECIFICATION_VIOLATION'
done
