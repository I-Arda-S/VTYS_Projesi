SELECT 'kampanya_gunluk_metrik' AS tablo, COUNT(*) AS partition_count
FROM pg_inherits
WHERE inhparent = 'public.kampanya_gunluk_metrik'::regclass
UNION ALL
SELECT 'reklam_grubu_gunluk_metrik', COUNT(*)
FROM pg_inherits
WHERE inhparent = 'public.reklam_grubu_gunluk_metrik'::regclass;

SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN ('kampanya_gunluk_metrik', 'reklam_grubu_gunluk_metrik')
ORDER BY tablename, indexname;

SELECT COUNT(*) AS benchmark_rows
FROM public.sorgu_olcumu;
