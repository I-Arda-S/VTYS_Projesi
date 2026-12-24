# Performance Benchmark

The project requirement is to compare the five core analytical query types on both the legacy schema and the new 3NF schema. The analytics file contains the new-schema query versions. The five equivalent legacy queries are provided in `05_legacy_queries/legacy_analytics_queries.sql` and use the actual legacy tables `legacy_kampanya_bilgi`, `legacy_kampanya_gunluk`, and `legacy_reklam_grubu_gunluk`.

## Automated run

`benchmark_olc.py` performs the measurement below: one warm-up run, then 7 alternating runs per query and schema, reporting the median run.

```bash
pip install -r backend/requirements.txt
python benchmark_olc.py            # measure and print only
python benchmark_olc.py --kaydet   # also insert 10 rows into SORGU_OLCUMU
```

## Procedure

1. Load the same logical dataset into the legacy and new schema.
2. Run `ANALYZE;` before measuring.
3. Execute each query separately with:

```sql
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
-- paste one query here
;
```

4. Record the actual `Execution Time`, actual returned row count, and the complete plan. Do not use estimated costs as execution time.
5. Run the five new-schema queries and their five matching legacy versions. Insert one row per query and schema into `public.sorgu_olcumu` (10 rows total):

```sql
INSERT INTO public.sorgu_olcumu
    (sorgu_adi, yapi, sure_ms, satir_sayisi, plan)
VALUES
    ('KPI_OZETI', 'ESKI', 0.000, 0, 'Paste the actual EXPLAIN ANALYZE plan here');
```

Replace all example values with measured values. Use `ESKI` for the legacy query and `YENI` for the corresponding new-schema query. Use these query names: `KPI_OZETI`, `HAREKETLI_7_GUN`, `DOD_WOW`, `MARKA_TOP_5`, and `HIERARCHICAL_DRILLDOWN`.

## Important

- Do not enter sample or guessed timings.
- Use the same date range, filters, and equivalent result logic for both schemas.
- Run each measurement under comparable database conditions. If you repeat runs, document whether you report the first run or an average.
- The schema's `SORGU_OLCUMU` table stores one row per query/schema measurement.
- `EXPLAIN ANALYZE` actually executes the query. Run it on the intended test database, not production.


## Query pairing

| Measurement name | New schema | Legacy schema |
|---|---|---|
| KPI_OZETI | Query 1 in `03_queries/analytics_queries.sql` | LQ1 |
| HAREKETLI_7_GUN | Query 2 | LQ2 |
| DOD_WOW | Query 3 | LQ3 |
| MARKA_TOP_5 | Query 4 | LQ4 |
| HIERARCHICAL_DRILLDOWN | Query 5 | LQ5 |

The DoD/WoW query in the new-schema file uses the latest date available in `kampanya_gunluk_metrik`, rather than assuming that `CURRENT_DATE` has generated data. The legacy DoD/WoW counterpart uses the latest date in `legacy_kampanya_gunluk`.
