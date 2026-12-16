SET in_null_as_unknown = 1;

SELECT toDate('2000-01-01') IN (toDateTime('2000-01-01 12:00:00'), NULL),
       toDate('2000-01-01') IN (materialize(toDateTime('2000-01-01 12:00:00')), NULL);
SELECT toDate32('2000-01-01') IN (toDateTime('2000-01-01 12:00:00'), NULL),
       toDate32('2000-01-01') IN (materialize(toDateTime('2000-01-01 12:00:00')), NULL);
SELECT toDate('2000-01-01') NOT IN (toDateTime('2000-01-01 12:00:00'), NULL),
       toDate('2000-01-01') NOT IN (materialize(toDateTime('2000-01-01 12:00:00')), NULL);
SELECT count() FROM VALUES('x Date', ('2000-01-01'))
WHERE x IN (materialize(toDateTime('2000-01-01 12:00:00')), NULL);

SELECT toDate('2000-01-01') IN materialize([toDateTime('2000-01-01 12:00:00'), NULL]);
SELECT toDate('2000-01-01') IN
       plus(materialize(toDateTime('2000-01-01 12:00:00')), toIntervalHour(1));

-- A prepared set gives the row-wise answer: a date matches the timestamps of its day,
-- other temporal pairs match only when the value converts exactly.
SELECT toDate('2000-01-01') IN (SELECT toDateTime('2000-01-01 12:00:00', 'UTC')),
       toDate('2000-01-01') IN (materialize(toDateTime('2000-01-01 12:00:00', 'UTC')));
SELECT toDate32('2000-01-01') IN (SELECT toDateTime64('2000-01-01 23:59:59.999', 3, 'UTC')),
       toDate32('2000-01-01') IN (materialize(toDateTime64('2000-01-01 23:59:59.999', 3, 'UTC')));
SELECT toDate('2000-01-01') IN (SELECT toDateTime('2000-01-01 05:00:00', 'Asia/Tokyo')),
       toDate('2000-01-01') IN (materialize(toDateTime('2000-01-01 05:00:00', 'Asia/Tokyo')));
SELECT toDate('1970-01-01') IN (SELECT toDateTime64('1950-01-01 00:00:00', 3, 'UTC')),
       toDate('1970-01-01') IN (materialize(toDateTime64('1950-01-01 00:00:00', 3, 'UTC')));
SELECT toDate('2000-01-01') IN (SELECT arrayJoin([toDateTime('2000-01-01 12:00:00', 'UTC'), NULL])),
       toDate('2000-01-02') IN (SELECT arrayJoin([toDateTime('2000-01-01 12:00:00', 'UTC'), NULL])),
       toDate('2000-01-02') IN (materialize(toDateTime('2000-01-01 12:00:00', 'UTC')), NULL),
       toDate('2000-01-02') NOT IN (SELECT arrayJoin([toDateTime('2000-01-01 12:00:00', 'UTC'), NULL]));
SELECT CAST(NULL AS Nullable(Date)) IN (SELECT toDateTime('2000-01-01 12:00:00', 'UTC')),
       CAST(NULL AS Nullable(Date)) IN (SELECT toDateTime('2000-01-01 12:00:00', 'UTC') WHERE 0);
SELECT toDateTime('2000-01-01 00:00:00', 'UTC') IN (SELECT toDate('2000-01-01')),
       toDateTime('2000-01-01 12:00:00', 'UTC') IN (SELECT toDate('2000-01-01')),
       toDateTime('2000-01-01 12:00:00', 'UTC') IN (materialize(toDate('2000-01-01')));
SELECT toDateTime64('2000-01-01 12:00:00.500', 3, 'UTC') IN (SELECT toDateTime('2000-01-01 12:00:00', 'UTC')),
       toDateTime64('2000-01-01 12:00:00.500', 3, 'UTC') IN (materialize(toDateTime('2000-01-01 12:00:00', 'UTC'))),
       toDateTime('2000-01-01 12:00:00', 'UTC') IN (SELECT toDateTime64('2000-01-01 12:00:00.000', 3, 'UTC')),
       toDateTime('2000-01-01 12:00:00', 'UTC') IN (SELECT toDateTime64('2000-01-01 12:00:00.500', 3, 'UTC'));
SELECT toDate32('1950-01-01') IN (SELECT toDate('1970-01-01')),
       toDate('2000-01-01') IN (SELECT toDate32('2000-01-01')),
       toDate32('2000-01-01') IN (SELECT toDate('2000-01-01'));

DROP TABLE IF EXISTS squality_temporal_days;
CREATE TABLE squality_temporal_days (d Date) ENGINE = MergeTree ORDER BY d SETTINGS index_granularity = 1;
INSERT INTO squality_temporal_days SELECT toDate('2000-01-01') + number FROM numbers(10);
SELECT count() FROM squality_temporal_days WHERE d IN (SELECT toDateTime('2000-01-05 12:00:00', 'UTC'));
SELECT count() FROM squality_temporal_days WHERE d IN (materialize(toDateTime('2000-01-05 12:00:00', 'UTC')));
SELECT count() FROM squality_temporal_days
WHERE d NOT IN (SELECT arrayJoin([toDateTime('2000-01-05 12:00:00', 'UTC'), NULL]));
DROP TABLE squality_temporal_days;

DROP TABLE IF EXISTS squality_temporal_stamps;
CREATE TABLE squality_temporal_stamps (t DateTime('UTC')) ENGINE = MergeTree ORDER BY t;
INSERT INTO squality_temporal_stamps VALUES ('2000-01-05 12:00:00');
SELECT toDate('2000-01-05') IN squality_temporal_stamps, toDate('2000-01-06') IN squality_temporal_stamps;
DROP TABLE squality_temporal_stamps;

DROP TABLE IF EXISTS squality_temporal_day_set;
CREATE TABLE squality_temporal_day_set (k Nullable(Date)) ENGINE = Set;
INSERT INTO squality_temporal_day_set VALUES ('2000-01-01'), (NULL);
SELECT toDateTime('2000-01-01 00:00:00', 'UTC') IN squality_temporal_day_set,
       toDateTime('2000-01-01 12:00:00', 'UTC') IN squality_temporal_day_set,
       toDate32('2000-01-01') IN squality_temporal_day_set;
DROP TABLE squality_temporal_day_set;
