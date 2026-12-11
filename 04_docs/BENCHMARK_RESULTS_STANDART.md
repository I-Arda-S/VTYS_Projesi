# VTYS Grup 10 – Gerçek Benchmark Ölçüm Sonuçları (`--mod standart`, 11.15M Metrik Satırı)

- **Veritabanı:** `vtys_proje` (PostgreSQL 18)
- **Veri Ölçeği:** 50 Marka, 200 Hesap, 5.000 Kampanya, 25.000 Reklam Grubu, 100.000 Reklam, **11.150.000 Metrik Satırı** (3.65M kampanya + 7.50M reklam grubu), 3.65M Skor, 7.30M Çekirdek Kodu
- **Toplam Veritabanı Boyutu:** `7307 MB`
- **Kayıt Tablosu:** `public.sorgu_olcumu` (10 satır kaydedildi)

## Özet Performans Kıyaslaması (`EXPLAIN (ANALYZE, BUFFERS)`)

| Sorgu Adı | Eski Yapı (`ESKI`, ms) | Yeni 3NF Şema (`YENI`, ms) | Hızlanma | Eski Satır | Yeni Satır |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `KPI_OZETI` | 1657.28 ms | **110.52 ms** | **14.99x** | 1 | 1 |
| `HAREKETLI_7_GUN` | 551.73 ms | **461.38 ms** | **1.20x** | 45.000 | 45.000 |
| `DOD_WOW` | 1150.09 ms | **101.62 ms** | **11.32x** | 5.000 | 5.000 |
| `MARKA_TOP_5` | 136.29 ms | **96.70 ms** | **1.41x** | 250 | 250 |
| `HIERARCHICAL_DRILLDOWN` | 15615.34 ms | **2700.06 ms** | **5.78x** | 30.250 | 30.250 |
| **TOPLAM (5 Sorgu)** | **19110.74 ms** | **3470.28 ms** | **5.51x** | — | — |

## Detaylı `EXPLAIN (ANALYZE, BUFFERS)` Planları

### KPI_OZETI (`1657.28 ms` → `110.52 ms`, **14.99x**)

#### Eski Yapı (`ESKI`)
```text
Aggregate  (cost=99888.28..99888.32 rows=1 width=208) (actual time=1643.852..1643.854 rows=1.00 loops=1)
  Buffers: shared hit=13968 read=9593 dirtied=16, temp read=632 written=633
  ->  Sort  (cost=99300.20..99398.21 rows=39205 width=97) (actual time=1612.264..1624.909 rows=45200.00 loops=1)
        Sort Key: g.kampanya_kodu
        Sort Method: external merge  Disk: 5056kB
        Buffers: shared hit=13968 read=9593 dirtied=16, temp read=632 written=633
        ->  Bitmap Heap Scan on legacy_kampanya_gunluk g  (cost=22562.72..94163.60 rows=39205 width=97) (actual time=1491.943..1507.010 rows=45200.00 loops=1)
              Recheck Cond: ((veri_tarihi >= (CURRENT_DATE - 9)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
              Heap Blocks: exact=1110
              Buffers: shared hit=13965 read=9593 dirtied=16
              ->  Bitmap Index Scan on unq_legacy_kampanya_tarih  (cost=0.00..22552.92 rows=39205 width=0) (actual time=1491.651..1491.652 rows=45450.00 loops=1)
                    Index Cond: ((veri_tarihi >= (CURRENT_DATE - 9)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                    Index Searches: 5001
                    Buffers: shared hit=13889 read=8559
Planning:
  Buffers: shared hit=132 read=8
Planning Time: 3.823 ms
Execution Time: 1657.280 ms
```

#### Yeni 3NF Şema (`YENI`)
```text
Aggregate  (cost=7161.11..7161.15 rows=1 width=208) (actual time=109.805..109.813 rows=1.00 loops=1)
  Buffers: shared hit=81 read=718
  ->  Sort  (cost=6486.01..6598.53 rows=45006 width=34) (actual time=92.515..95.031 rows=45000.00 loops=1)
        Sort Key: k.kampanya_id
        Sort Method: quicksort  Memory: 3690kB
        Buffers: shared hit=81 read=718
        ->  Hash Join  (cost=276.50..3007.54 rows=45006 width=34) (actual time=3.557..78.416 rows=45000.00 loops=1)
              Hash Cond: (rh.marka_id = m.marka_id)
              Buffers: shared hit=78 read=718
              ->  Hash Join  (cost=274.37..2877.26 rows=45006 width=42) (actual time=3.429..67.820 rows=45000.00 loops=1)
                    Hash Cond: (rh.platform_id = p.platform_id)
                    Buffers: shared hit=77 read=718
                    ->  Hash Join  (cost=273.30..2591.15 rows=45006 width=44) (actual time=3.393..56.130 rows=45000.00 loops=1)
                          Hash Cond: (k.hesap_id = rh.hesap_id)
                          Buffers: shared hit=76 read=718
                          ->  Hash Join  (cost=265.80..2463.01 rows=45006 width=42) (actual time=3.174..43.966 rows=45000.00 loops=1)
                                Hash Cond: (kgm.kampanya_id = k.kampanya_id)
                                Buffers: shared hit=74 read=717
                                ->  Append  (cost=0.30..2079.27 rows=45006 width=38) (actual time=0.618..28.787 rows=45000.00 loops=1)
                                      Buffers: shared hit=69 read=569
                                      Subplans Removed: 49
                                      ->  Index Scan using p_kampanya_metrik_2026_12_veri_tarihi_idx on p_kampanya_metrik_2026_12 kgm_1  (cost=0.30..1654.44 rows=44957 width=38) (actual time=0.612..24.895 rows=45000.00 loops=1)
                                            Index Cond: ((veri_tarihi >= (CURRENT_DATE - 9)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                            Index Searches: 1
                                            Buffers: shared hit=69 read=569
                                ->  Hash  (cost=203.00..203.00 rows=5000 width=16) (actual time=2.486..2.487 rows=5000.00 loops=1)
                                      Buckets: 8192  Batches: 1  Memory Usage: 299kB
                                      Buffers: shared hit=5 read=148
                                      ->  Seq Scan on kampanya k  (cost=0.00..203.00 rows=5000 width=16) (actual time=0.086..1.674 rows=5000.00 loops=1)
                                            Buffers: shared hit=5 read=148
                          ->  Hash  (cost=5.00..5.00 rows=200 width=18) (actual time=0.203..0.204 rows=200.00 loops=1)
                                Buckets: 1024  Batches: 1  Memory Usage: 19kB
                                Buffers: shared hit=2 read=1
                                ->  Seq Scan on reklam_hesabi rh  (cost=0.00..5.00 rows=200 width=18) (actual time=0.033..0.153 rows=200.00 loops=1)
                                      Buffers: shared hit=2 read=1
                    ->  Hash  (cost=1.03..1.03 rows=3 width=2) (actual time=0.019..0.020 rows=3.00 loops=1)
                          Buckets: 1024  Batches: 1  Memory Usage: 9kB
                          Buffers: shared hit=1
                          ->  Seq Scan on platform p  (cost=0.00..1.03 rows=3 width=2) (actual time=0.011..0.011 rows=3.00 loops=1)
                                Buffers: shared hit=1
              ->  Hash  (cost=1.50..1.50 rows=50 width=8) (actual time=0.043..0.043 rows=50.00 loops=1)
                    Buckets: 1024  Batches: 1  Memory Usage: 10kB
                    Buffers: shared hit=1
                    ->  Seq Scan on marka m  (cost=0.00..1.50 rows=50 width=8) (actual time=0.024..0.029 rows=50.00 loops=1)
                          Buffers: shared hit=1
Planning:
  Buffers: shared hit=4915 read=157
Planning Time: 151.793 ms
Execution Time: 110.523 ms
```

### HAREKETLI_7_GUN (`551.73 ms` → `461.38 ms`, **1.20x**)

#### Eski Yapı (`ESKI`)
```text
Subquery Scan on r  (cost=116282.25..136447.13 rows=366 width=157) (actual time=145.802..547.161 rows=45000.00 loops=1)
  Filter: ((r.veri_tarihi >= (CURRENT_DATE - 9)) AND (r.veri_tarihi <= (CURRENT_DATE - 1)))
  Rows Removed by Filter: 35000
  Buffers: shared hit=24274 read=857 dirtied=12
  ->  WindowAgg  (cost=116282.25..134617.93 rows=73168 width=157) (actual time=145.775..533.529 rows=80000.00 loops=1)
        Window: w1 AS (PARTITION BY daily.kampanya_kodu ORDER BY daily.veri_tarihi ROWS BETWEEN '6'::bigint PRECEDING AND CURRENT ROW)
        Storage: Memory  Maximum Storage: 18kB
        Buffers: shared hit=24274 read=857 dirtied=12
        ->  Incremental Sort  (cost=116282.00..132239.97 rows=73168 width=189) (actual time=145.736..368.875 rows=80000.00 loops=1)
              Sort Key: daily.kampanya_kodu, daily.veri_tarihi
              Presorted Key: daily.kampanya_kodu
              Full-sort Groups: 2500  Sort Method: quicksort  Average Memory: 30kB  Peak Memory: 30kB
              Buffers: shared hit=24274 read=857 dirtied=12
              ->  Subquery Scan on daily  (cost=116206.43..128206.21 rows=73168 width=189) (actual time=145.652..321.184 rows=80000.00 loops=1)
                    Buffers: shared hit=24274 read=857 dirtied=12
                    ->  GroupAggregate  (cost=116206.43..128206.21 rows=73168 width=189) (actual time=145.651..311.392 rows=80000.00 loops=1)
                          Group Key: g.kampanya_kodu, b.kampanya_adi, g.veri_tarihi
                          Buffers: shared hit=24274 read=857 dirtied=12
                          ->  Gather Merge  (cost=116206.43..126011.17 rows=73168 width=141) (actual time=145.622..237.704 rows=80000.00 loops=1)
                                Workers Planned: 2
                                Workers Launched: 2
                                Buffers: shared hit=24274 read=857 dirtied=12
                                ->  Incremental Sort  (cost=115206.41..116565.75 rows=30487 width=141) (actual time=100.344..151.906 rows=26666.67 loops=3)
                                      Sort Key: g.kampanya_kodu, b.kampanya_adi, g.veri_tarihi
                                      Presorted Key: g.kampanya_kodu
                                      Full-sort Groups: 694  Sort Method: quicksort  Average Memory: 30kB  Peak Memory: 30kB
                                      Buffers: shared hit=24274 read=857 dirtied=12
                                      Worker 0:  Full-sort Groups: 852  Sort Method: quicksort  Average Memory: 30kB  Peak Memory: 30kB
                                      Worker 1:  Full-sort Groups: 787  Sort Method: quicksort  Average Memory: 29kB  Peak Memory: 29kB
                                      ->  Merge Join  (cost=115206.23..115687.08 rows=30487 width=141) (actual time=100.143..114.297 rows=26666.67 loops=3)
                                            Merge Cond: (g.kampanya_kodu = b.kampanya_kodu)
                                            Buffers: shared hit=24138 read=857 dirtied=12
                                            ->  Sort  (cost=114670.04..114746.29 rows=30499 width=93) (actual time=96.382..98.180 rows=26667.67 loops=3)
                                                  Sort Key: g.kampanya_kodu
                                                  Sort Method: quicksort  Memory: 3315kB
                                                  Buffers: shared hit=23601 read=857 dirtied=12
                                                  Worker 0:  Sort Method: quicksort  Memory: 3940kB
                                                  Worker 1:  Sort Method: quicksort  Memory: 3687kB
                                                  ->  Parallel Bitmap Heap Scan on legacy_kampanya_gunluk g  (cost=22921.42..112398.40 rows=30499 width=93) (actual time=34.240..44.214 rows=26733.33 loops=3)
                                                        Recheck Cond: ((veri_tarihi >= (CURRENT_DATE - 16)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                                        Heap Blocks: exact=580
                                                        Buffers: shared hit=23601 read=857 dirtied=12
                                                        Worker 0:  Heap Blocks: exact=719
                                                        Worker 1:  Heap Blocks: exact=669
                                                        ->  Bitmap Index Scan on unq_legacy_kampanya_tarih  (cost=0.00..22903.12 rows=73197 width=0) (actual time=71.942..71.942 rows=80700.00 loops=1)
                                                              Index Cond: ((veri_tarihi >= (CURRENT_DATE - 16)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                                              Index Searches: 5001
                                                              Buffers: shared hit=22448
                                            ->  Sort  (cost=536.19..548.69 rows=5000 width=113) (actual time=3.753..4.095 rows=5000.00 loops=3)
                                                  Sort Key: b.kampanya_kodu
                                                  Sort Method: quicksort  Memory: 840kB
                                                  Buffers: shared hit=537
                                                  Worker 0:  Sort Method: quicksort  Memory: 840kB
                                                  Worker 1:  Sort Method: quicksort  Memory: 840kB
                                                  ->  Seq Scan on legacy_kampanya_bilgi b  (cost=0.00..229.00 rows=5000 width=113) (actual time=0.755..2.172 rows=5000.00 loops=3)
                                                        Buffers: shared hit=537
Planning:
  Buffers: shared hit=222 read=5
Planning Time: 4.330 ms
Execution Time: 551.734 ms
```

#### Yeni 3NF Şema (`YENI`)
```text
Subquery Scan on rolling  (cost=14384.55..21600.07 rows=401 width=124) (actual time=117.704..447.194 rows=45000.00 loops=1)
  Filter: ((rolling.veri_tarihi >= (CURRENT_DATE - 9)) AND (rolling.veri_tarihi <= (CURRENT_DATE - 1)))
  Rows Removed by Filter: 35000
  Buffers: shared hit=834 read=458, temp read=947 written=949
  ->  WindowAgg  (cost=14384.55..19595.74 rows=80173 width=124) (actual time=117.657..428.947 rows=80000.00 loops=1)
        Window: w1 AS (PARTITION BY daily.kampanya_id ORDER BY daily.veri_tarihi ROWS BETWEEN '6'::bigint PRECEDING AND CURRENT ROW)
        Storage: Memory  Maximum Storage: 18kB
        Buffers: shared hit=834 read=458, temp read=947 written=949
        ->  Subquery Scan on daily  (cost=14384.50..16990.12 rows=80173 width=156) (actual time=117.605..265.592 rows=80000.00 loops=1)
              Buffers: shared hit=834 read=458, temp read=947 written=949
              ->  GroupAggregate  (cost=14384.50..16990.12 rows=80173 width=156) (actual time=117.604..254.677 rows=80000.00 loops=1)
                    Group Key: k.kampanya_id, m.veri_tarihi
                    Buffers: shared hit=834 read=458, temp read=947 written=949
                    ->  Sort  (cost=14384.50..14584.93 rows=80173 width=82) (actual time=117.567..145.954 rows=80000.00 loops=1)
                          Sort Key: k.kampanya_id, m.veri_tarihi
                          Sort Method: external merge  Disk: 7576kB
                          Buffers: shared hit=834 read=458, temp read=947 written=949
                          ->  Hash Join  (cost=265.80..4014.57 rows=80173 width=82) (actual time=3.913..64.414 rows=80000.00 loops=1)
                                Hash Cond: (m.kampanya_id = k.kampanya_id)
                                Buffers: shared hit=828 read=458
                                ->  Append  (cost=0.30..3538.44 rows=80173 width=34) (actual time=0.644..40.837 rows=80000.00 loops=1)
                                      Buffers: shared hit=675 read=458
                                      Subplans Removed: 48
                                      ->  Index Scan using p_kampanya_metrik_2026_11_veri_tarihi_idx on p_kampanya_metrik_2026_11 m_1  (cost=0.30..1107.81 rows=30125 width=34) (actual time=0.640..16.601 rows=30000.00 loops=1)
                                            Index Cond: ((veri_tarihi >= (CURRENT_DATE - 16)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                            Index Searches: 1
                                            Buffers: shared hit=33 read=392
                                      ->  Index Scan using p_kampanya_metrik_2026_12_veri_tarihi_idx on p_kampanya_metrik_2026_12 m_2  (cost=0.30..1838.30 rows=50000 width=34) (actual time=0.360..17.110 rows=50000.00 loops=1)
                                            Index Cond: ((veri_tarihi >= (CURRENT_DATE - 16)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                            Index Searches: 1
                                            Buffers: shared hit=642 read=66
                                ->  Hash  (cost=203.00..203.00 rows=5000 width=56) (actual time=3.181..3.183 rows=5000.00 loops=1)
                                      Buckets: 8192  Batches: 1  Memory Usage: 494kB
                                      Buffers: shared hit=153
                                      ->  Seq Scan on kampanya k  (cost=0.00..203.00 rows=5000 width=56) (actual time=0.035..1.939 rows=5000.00 loops=1)
                                            Buffers: shared hit=153
Planning:
  Buffers: shared hit=4467
Planning Time: 116.489 ms
Execution Time: 461.375 ms
```

### DOD_WOW (`1150.09 ms` → `101.62 ms`, **11.32x**)

#### Eski Yapı (`ESKI`)
```text
Sort  (cost=214095.33..214095.52 rows=75 width=444) (actual time=1135.313..1135.943 rows=5000.00 loops=1)
  Sort Key: d.harcama DESC
  Sort Method: quicksort  Memory: 896kB
  Buffers: shared hit=24787 read=87073, temp read=118 written=279
  CTE date_anchor
    ->  Finalize Aggregate  (cost=109052.51..109052.52 rows=1 width=4) (actual time=980.788..980.883 rows=1.00 loops=1)
          Buffers: shared hit=1968 read=87073
          ->  Gather  (cost=109052.29..109052.50 rows=2 width=4) (actual time=980.520..980.871 rows=3.00 loops=1)
                Workers Planned: 2
                Workers Launched: 2
                Buffers: shared hit=1968 read=87073
                ->  Partial Aggregate  (cost=108052.29..108052.30 rows=1 width=4) (actual time=944.377..944.378 rows=1.00 loops=3)
                      Buffers: shared hit=1968 read=87073
                      ->  Parallel Seq Scan on legacy_kampanya_gunluk  (cost=0.00..104250.03 rows=1520903 width=4) (actual time=1.664..811.949 rows=1216733.33 loops=3)
                            Buffers: shared hit=1968 read=87073
  CTE daily
    ->  HashAggregate  (cost=102768.14..103030.29 rows=14980 width=173) (actual time=87.362..109.862 rows=15000.00 loops=1)
          Group Key: g.kampanya_kodu, g.veri_tarihi
          Batches: 5  Memory Usage: 8241kB  Disk Usage: 1576kB
          Buffers: shared hit=22816, temp read=118 written=279
          ->  Nested Loop  (cost=63074.31..102543.44 rows=14980 width=101) (actual time=65.383..70.825 rows=15000.00 loops=1)
                Buffers: shared hit=22816
                ->  CTE Scan on date_anchor a_2  (cost=0.00..0.02 rows=1 width=4) (actual time=0.000..0.002 rows=1.00 loops=1)
                      Storage: Memory  Maximum Storage: 17kB
                ->  Bitmap Heap Scan on legacy_kampanya_gunluk g  (cost=63074.31..102393.62 rows=14980 width=101) (actual time=65.376..68.045 rows=15000.00 loops=1)
                      Recheck Cond: ((veri_tarihi = a_2.date_to) OR (veri_tarihi = (a_2.date_to - 1)) OR (veri_tarihi = (a_2.date_to - 7)))
                      Heap Blocks: exact=368
                      Buffers: shared hit=22816
                      ->  Bitmap Index Scan on unq_legacy_kampanya_tarih  (cost=0.00..63070.57 rows=15001 width=0) (actual time=65.245..65.245 rows=15000.00 loops=1)
                            Index Cond: (veri_tarihi = ANY (ARRAY[a_2.date_to, (a_2.date_to - 1), (a_2.date_to - 7)]))
                            Index Searches: 5001
                            Buffers: shared hit=22448
  ->  Hash Right Join  (cost=1183.76..2010.19 rows=75 width=444) (actual time=1110.664..1131.831 rows=5000.00 loops=1)
        Hash Cond: ((w.kampanya_kodu = d.kampanya_kodu) AND (w.veri_tarihi = (a.date_to - 7)))
        Buffers: shared hit=24784 read=87073, temp read=118 written=279
        ->  CTE Scan on daily w  (cost=0.00..299.60 rows=14980 width=304) (actual time=0.004..1.716 rows=15000.00 loops=1)
              Storage: Memory  Maximum Storage: 1886kB
        ->  Hash  (cost=1182.63..1182.63 rows=75 width=344) (actual time=1110.574..1110.581 rows=5000.00 loops=1)
              Buckets: 8192 (originally 1024)  Batches: 1 (originally 1)  Memory Usage: 753kB
              Buffers: shared hit=24784 read=87073, temp read=118 written=279
              ->  Hash Right Join  (cost=358.45..1182.63 rows=75 width=344) (actual time=1102.313..1108.152 rows=5000.00 loops=1)
                    Hash Cond: ((y.kampanya_kodu = d.kampanya_kodu) AND (y.veri_tarihi = (a.date_to - 1)))
                    Buffers: shared hit=24784 read=87073, temp read=118 written=279
                    ->  CTE Scan on daily y  (cost=0.00..299.60 rows=14980 width=304) (actual time=0.001..1.268 rows=15000.00 loops=1)
                          Storage: Memory  Maximum Storage: 1886kB
                    ->  Hash  (cost=357.33..357.33 rows=75 width=304) (actual time=1102.300..1102.305 rows=5000.00 loops=1)
                          Buckets: 8192 (originally 1024)  Batches: 1 (originally 1)  Memory Usage: 670kB
                          Buffers: shared hit=24784 read=87073, temp read=118 written=279
                          ->  Nested Loop  (cost=0.03..357.33 rows=75 width=304) (actual time=1080.762..1100.347 rows=5000.00 loops=1)
                                Buffers: shared hit=24784 read=87073, temp read=118 written=279
                                ->  CTE Scan on date_anchor a  (cost=0.00..0.02 rows=1 width=4) (actual time=980.792..980.793 rows=1.00 loops=1)
                                      Storage: Memory  Maximum Storage: 17kB
                                      Buffers: shared hit=1968 read=87073
                                ->  Hash Join  (cost=0.03..356.56 rows=75 width=300) (actual time=99.965..118.934 rows=5000.00 loops=1)
                                      Hash Cond: (d.veri_tarihi = a_1.date_to)
                                      Buffers: shared hit=22816, temp read=118 written=279
                                      ->  CTE Scan on daily d  (cost=0.00..299.60 rows=14980 width=304) (actual time=87.366..116.540 rows=15000.00 loops=1)
                                            Storage: Memory  Maximum Storage: 1886kB
                                            Buffers: shared hit=22816, temp read=118 written=279
                                      ->  Hash  (cost=0.02..0.02 rows=1 width=4) (actual time=0.005..0.006 rows=1.00 loops=1)
                                            Buckets: 1024  Batches: 1  Memory Usage: 9kB
                                            ->  CTE Scan on date_anchor a_1  (cost=0.00..0.02 rows=1 width=4) (actual time=0.001..0.001 rows=1.00 loops=1)
                                                  Storage: Memory  Maximum Storage: 17kB
Planning:
  Buffers: shared hit=151
Planning Time: 2.023 ms
Execution Time: 1150.086 ms
```

#### Yeni 3NF Şema (`YENI`)
```text
Sort  (cost=21099.24..21099.42 rows=75 width=264) (actual time=85.596..85.879 rows=5000.00 loops=1)
  Sort Key: d.harcama DESC
  Sort Method: quicksort  Memory: 570kB
  Buffers: shared hit=273 read=46, temp read=58 written=127
  CTE date_anchor
    ->  Result  (cost=11.95..11.96 rows=1 width=4) (actual time=15.163..15.177 rows=1.00 loops=1)
          Buffers: shared hit=54 read=46
          InitPlan 1
            ->  Limit  (cost=11.90..11.95 rows=1 width=4) (actual time=15.147..15.160 rows=1.00 loops=1)
                  Buffers: shared hit=54 read=46
                  ->  Merge Append  (cost=11.90..188093.48 rows=3650025 width=4) (actual time=15.143..15.155 rows=1.00 loops=1)
                        Sort Key: kampanya_gunluk_metrik.veri_tarihi DESC
                        Buffers: shared hit=54 read=46
                        ->  Index Only Scan Backward using p_kampanya_metrik_2024_12_veri_tarihi_idx on p_kampanya_metrik_2024_12 kampanya_gunluk_metrik_1  (cost=0.29..1919.29 rows=105000 width=4) (actual time=0.701..0.702 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_01_veri_tarihi_idx on p_kampanya_metrik_2025_01 kampanya_gunluk_metrik_2  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.597..0.598 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_02_veri_tarihi_idx on p_kampanya_metrik_2025_02 kampanya_gunluk_metrik_3  (cost=0.29..2556.30 rows=140000 width=4) (actual time=0.511..0.512 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_03_veri_tarihi_idx on p_kampanya_metrik_2025_03 kampanya_gunluk_metrik_4  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.637..0.637 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_04_veri_tarihi_idx on p_kampanya_metrik_2025_04 kampanya_gunluk_metrik_5  (cost=0.29..2738.30 rows=150000 width=4) (actual time=0.462..0.463 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_05_veri_tarihi_idx on p_kampanya_metrik_2025_05 kampanya_gunluk_metrik_6  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.600..0.600 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_06_veri_tarihi_idx on p_kampanya_metrik_2025_06 kampanya_gunluk_metrik_7  (cost=0.29..2738.30 rows=150000 width=4) (actual time=0.763..0.763 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_07_veri_tarihi_idx on p_kampanya_metrik_2025_07 kampanya_gunluk_metrik_8  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.619..0.619 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_08_veri_tarihi_idx on p_kampanya_metrik_2025_08 kampanya_gunluk_metrik_9  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.834..0.834 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_09_veri_tarihi_idx on p_kampanya_metrik_2025_09 kampanya_gunluk_metrik_10  (cost=0.29..2738.30 rows=150000 width=4) (actual time=0.670..0.670 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_10_veri_tarihi_idx on p_kampanya_metrik_2025_10 kampanya_gunluk_metrik_11  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.669..0.669 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_11_veri_tarihi_idx on p_kampanya_metrik_2025_11 kampanya_gunluk_metrik_12  (cost=0.29..2738.30 rows=150000 width=4) (actual time=0.696..0.696 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2025_12_veri_tarihi_idx on p_kampanya_metrik_2025_12 kampanya_gunluk_metrik_13  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.466..0.466 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_01_veri_tarihi_idx on p_kampanya_metrik_2026_01 kampanya_gunluk_metrik_14  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.560..0.560 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_02_veri_tarihi_idx on p_kampanya_metrik_2026_02 kampanya_gunluk_metrik_15  (cost=0.29..2556.30 rows=140000 width=4) (actual time=0.560..0.560 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_03_veri_tarihi_idx on p_kampanya_metrik_2026_03 kampanya_gunluk_metrik_16  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.587..0.587 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_04_veri_tarihi_idx on p_kampanya_metrik_2026_04 kampanya_gunluk_metrik_17  (cost=0.29..2738.30 rows=150000 width=4) (actual time=0.657..0.657 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_05_veri_tarihi_idx on p_kampanya_metrik_2026_05 kampanya_gunluk_metrik_18  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.473..0.473 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_06_veri_tarihi_idx on p_kampanya_metrik_2026_06 kampanya_gunluk_metrik_19  (cost=0.29..2738.30 rows=150000 width=4) (actual time=0.580..0.580 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_07_veri_tarihi_idx on p_kampanya_metrik_2026_07 kampanya_gunluk_metrik_20  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.563..0.563 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_08_veri_tarihi_idx on p_kampanya_metrik_2026_08 kampanya_gunluk_metrik_21  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.498..0.498 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_09_veri_tarihi_idx on p_kampanya_metrik_2026_09 kampanya_gunluk_metrik_22  (cost=0.29..2738.30 rows=150000 width=4) (actual time=0.591..0.591 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_10_veri_tarihi_idx on p_kampanya_metrik_2026_10 kampanya_gunluk_metrik_23  (cost=0.29..2829.30 rows=155000 width=4) (actual time=0.767..0.767 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1 read=2
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_11_veri_tarihi_idx on p_kampanya_metrik_2026_11 kampanya_gunluk_metrik_24  (cost=0.29..2738.30 rows=150000 width=4) (actual time=0.393..0.393 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=3
                        ->  Index Only Scan Backward using p_kampanya_metrik_2026_12_veri_tarihi_idx on p_kampanya_metrik_2026_12 kampanya_gunluk_metrik_25  (cost=0.29..918.29 rows=50000 width=4) (actual time=0.176..0.176 rows=1.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=3
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_01_veri_tarihi_idx on p_kampanya_metrik_2027_01 kampanya_gunluk_metrik_26  (cost=0.12..8.14 rows=1 width=4) (actual time=0.028..0.028 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_02_veri_tarihi_idx on p_kampanya_metrik_2027_02 kampanya_gunluk_metrik_27  (cost=0.12..8.14 rows=1 width=4) (actual time=0.023..0.023 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_03_veri_tarihi_idx on p_kampanya_metrik_2027_03 kampanya_gunluk_metrik_28  (cost=0.12..8.14 rows=1 width=4) (actual time=0.015..0.015 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_04_veri_tarihi_idx on p_kampanya_metrik_2027_04 kampanya_gunluk_metrik_29  (cost=0.12..8.14 rows=1 width=4) (actual time=0.022..0.022 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_05_veri_tarihi_idx on p_kampanya_metrik_2027_05 kampanya_gunluk_metrik_30  (cost=0.12..8.14 rows=1 width=4) (actual time=0.022..0.022 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_06_veri_tarihi_idx on p_kampanya_metrik_2027_06 kampanya_gunluk_metrik_31  (cost=0.12..8.14 rows=1 width=4) (actual time=0.021..0.021 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_07_veri_tarihi_idx on p_kampanya_metrik_2027_07 kampanya_gunluk_metrik_32  (cost=0.12..8.14 rows=1 width=4) (actual time=0.013..0.013 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_08_veri_tarihi_idx on p_kampanya_metrik_2027_08 kampanya_gunluk_metrik_33  (cost=0.12..8.14 rows=1 width=4) (actual time=0.027..0.027 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_09_veri_tarihi_idx on p_kampanya_metrik_2027_09 kampanya_gunluk_metrik_34  (cost=0.12..8.14 rows=1 width=4) (actual time=0.021..0.021 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_10_veri_tarihi_idx on p_kampanya_metrik_2027_10 kampanya_gunluk_metrik_35  (cost=0.12..8.14 rows=1 width=4) (actual time=0.019..0.019 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_11_veri_tarihi_idx on p_kampanya_metrik_2027_11 kampanya_gunluk_metrik_36  (cost=0.12..8.14 rows=1 width=4) (actual time=0.027..0.028 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2027_12_veri_tarihi_idx on p_kampanya_metrik_2027_12 kampanya_gunluk_metrik_37  (cost=0.12..8.14 rows=1 width=4) (actual time=0.024..0.024 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_01_veri_tarihi_idx on p_kampanya_metrik_2028_01 kampanya_gunluk_metrik_38  (cost=0.12..8.14 rows=1 width=4) (actual time=0.023..0.023 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_02_veri_tarihi_idx on p_kampanya_metrik_2028_02 kampanya_gunluk_metrik_39  (cost=0.12..8.14 rows=1 width=4) (actual time=0.019..0.019 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_03_veri_tarihi_idx on p_kampanya_metrik_2028_03 kampanya_gunluk_metrik_40  (cost=0.12..8.14 rows=1 width=4) (actual time=0.017..0.017 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_04_veri_tarihi_idx on p_kampanya_metrik_2028_04 kampanya_gunluk_metrik_41  (cost=0.12..8.14 rows=1 width=4) (actual time=0.020..0.020 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_05_veri_tarihi_idx on p_kampanya_metrik_2028_05 kampanya_gunluk_metrik_42  (cost=0.12..8.14 rows=1 width=4) (actual time=0.021..0.021 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_06_veri_tarihi_idx on p_kampanya_metrik_2028_06 kampanya_gunluk_metrik_43  (cost=0.12..8.14 rows=1 width=4) (actual time=0.011..0.011 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_07_veri_tarihi_idx on p_kampanya_metrik_2028_07 kampanya_gunluk_metrik_44  (cost=0.12..8.14 rows=1 width=4) (actual time=0.018..0.019 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_08_veri_tarihi_idx on p_kampanya_metrik_2028_08 kampanya_gunluk_metrik_45  (cost=0.12..8.14 rows=1 width=4) (actual time=0.020..0.020 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_09_veri_tarihi_idx on p_kampanya_metrik_2028_09 kampanya_gunluk_metrik_46  (cost=0.12..8.14 rows=1 width=4) (actual time=0.016..0.016 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_10_veri_tarihi_idx on p_kampanya_metrik_2028_10 kampanya_gunluk_metrik_47  (cost=0.12..8.14 rows=1 width=4) (actual time=0.012..0.012 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_11_veri_tarihi_idx on p_kampanya_metrik_2028_11 kampanya_gunluk_metrik_48  (cost=0.12..8.14 rows=1 width=4) (actual time=0.013..0.013 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_2028_12_veri_tarihi_idx on p_kampanya_metrik_2028_12 kampanya_gunluk_metrik_49  (cost=0.12..8.14 rows=1 width=4) (actual time=0.014..0.015 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
                        ->  Index Only Scan Backward using p_kampanya_metrik_default_veri_tarihi_idx on p_kampanya_metrik_default kampanya_gunluk_metrik_50  (cost=0.12..8.14 rows=1 width=4) (actual time=0.015..0.015 rows=0.00 loops=1)
                              Heap Fetches: 0
                              Index Searches: 1
                              Buffers: shared hit=1
  CTE daily
    ->  HashAggregate  (cost=18812.97..19075.12 rows=14980 width=116) (actual time=22.783..42.673 rows=15000.00 loops=1)
          Group Key: kampanya_gunluk_metrik_51.kampanya_id, kampanya_gunluk_metrik_51.veri_tarihi
          Batches: 5  Memory Usage: 8241kB  Disk Usage: 696kB
          Buffers: shared hit=216, temp read=58 written=127
          ->  Nested Loop  (cost=0.30..18588.27 rows=14980 width=38) (actual time=0.092..8.030 rows=15000.00 loops=1)
                Buffers: shared hit=216
                ->  CTE Scan on date_anchor  (cost=0.00..0.02 rows=1 width=4) (actual time=0.001..0.003 rows=1.00 loops=1)
                      Storage: Memory  Maximum Storage: 17kB
                ->  Append  (cost=0.30..14971.90 rows=361635 width=38) (actual time=0.077..6.152 rows=15000.00 loops=1)
                      Buffers: shared hit=216
                      ->  Index Scan using p_kampanya_metrik_2024_12_veri_tarihi_idx on p_kampanya_metrik_2024_12 kampanya_gunluk_metrik_52  (cost=0.30..522.38 rows=14297 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_01_veri_tarihi_idx on p_kampanya_metrik_2025_01 kampanya_gunluk_metrik_53  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_02_veri_tarihi_idx on p_kampanya_metrik_2025_02 kampanya_gunluk_metrik_54  (cost=0.30..527.39 rows=14471 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_03_veri_tarihi_idx on p_kampanya_metrik_2025_03 kampanya_gunluk_metrik_55  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_04_veri_tarihi_idx on p_kampanya_metrik_2025_04 kampanya_gunluk_metrik_56  (cost=0.30..526.39 rows=14506 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_05_veri_tarihi_idx on p_kampanya_metrik_2025_05 kampanya_gunluk_metrik_57  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_06_veri_tarihi_idx on p_kampanya_metrik_2025_06 kampanya_gunluk_metrik_58  (cost=0.30..526.39 rows=14506 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_07_veri_tarihi_idx on p_kampanya_metrik_2025_07 kampanya_gunluk_metrik_59  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_08_veri_tarihi_idx on p_kampanya_metrik_2025_08 kampanya_gunluk_metrik_60  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_09_veri_tarihi_idx on p_kampanya_metrik_2025_09 kampanya_gunluk_metrik_61  (cost=0.30..526.39 rows=14506 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_10_veri_tarihi_idx on p_kampanya_metrik_2025_10 kampanya_gunluk_metrik_62  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_11_veri_tarihi_idx on p_kampanya_metrik_2025_11 kampanya_gunluk_metrik_63  (cost=0.30..526.39 rows=14506 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2025_12_veri_tarihi_idx on p_kampanya_metrik_2025_12 kampanya_gunluk_metrik_64  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_01_veri_tarihi_idx on p_kampanya_metrik_2026_01 kampanya_gunluk_metrik_65  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_02_veri_tarihi_idx on p_kampanya_metrik_2026_02 kampanya_gunluk_metrik_66  (cost=0.30..527.39 rows=14471 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_03_veri_tarihi_idx on p_kampanya_metrik_2026_03 kampanya_gunluk_metrik_67  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_04_veri_tarihi_idx on p_kampanya_metrik_2026_04 kampanya_gunluk_metrik_68  (cost=0.30..526.39 rows=14506 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_05_veri_tarihi_idx on p_kampanya_metrik_2026_05 kampanya_gunluk_metrik_69  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_06_veri_tarihi_idx on p_kampanya_metrik_2026_06 kampanya_gunluk_metrik_70  (cost=0.30..526.39 rows=14506 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_07_veri_tarihi_idx on p_kampanya_metrik_2026_07 kampanya_gunluk_metrik_71  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_08_veri_tarihi_idx on p_kampanya_metrik_2026_08 kampanya_gunluk_metrik_72  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_09_veri_tarihi_idx on p_kampanya_metrik_2026_09 kampanya_gunluk_metrik_73  (cost=0.30..526.39 rows=14506 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_10_veri_tarihi_idx on p_kampanya_metrik_2026_10 kampanya_gunluk_metrik_74  (cost=0.30..527.39 rows=14521 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_11_veri_tarihi_idx on p_kampanya_metrik_2026_11 kampanya_gunluk_metrik_75  (cost=0.30..526.39 rows=14506 width=38) (never executed)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 0
                      ->  Index Scan using p_kampanya_metrik_2026_12_veri_tarihi_idx on p_kampanya_metrik_2026_12 kampanya_gunluk_metrik_76  (cost=0.29..519.38 rows=13550 width=38) (actual time=0.055..4.944 rows=15000.00 loops=1)
                            Index Cond: (veri_tarihi = ANY (ARRAY[date_anchor.date_to, (date_anchor.date_to - 1), (date_anchor.date_to - 7)]))
                            Index Searches: 2
                            Buffers: shared hit=216
                      ->  Seq Scan on p_kampanya_metrik_2027_01 kampanya_gunluk_metrik_77  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_02 kampanya_gunluk_metrik_78  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_03 kampanya_gunluk_metrik_79  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_04 kampanya_gunluk_metrik_80  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_05 kampanya_gunluk_metrik_81  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_06 kampanya_gunluk_metrik_82  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_07 kampanya_gunluk_metrik_83  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_08 kampanya_gunluk_metrik_84  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_09 kampanya_gunluk_metrik_85  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_10 kampanya_gunluk_metrik_86  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_11 kampanya_gunluk_metrik_87  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2027_12 kampanya_gunluk_metrik_88  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_01 kampanya_gunluk_metrik_89  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_02 kampanya_gunluk_metrik_90  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_03 kampanya_gunluk_metrik_91  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_04 kampanya_gunluk_metrik_92  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_05 kampanya_gunluk_metrik_93  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_06 kampanya_gunluk_metrik_94  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_07 kampanya_gunluk_metrik_95  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_08 kampanya_gunluk_metrik_96  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_09 kampanya_gunluk_metrik_97  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_10 kampanya_gunluk_metrik_98  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_11 kampanya_gunluk_metrik_99  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_2028_12 kampanya_gunluk_metrik_100  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
                      ->  Seq Scan on p_kampanya_metrik_default kampanya_gunluk_metrik_101  (cost=0.00..0.00 rows=1 width=50) (never executed)
                            Filter: ((veri_tarihi = date_anchor.date_to) OR (veri_tarihi = (date_anchor.date_to - 1)) OR (veri_tarihi = (date_anchor.date_to - 7)))
  ->  Hash Right Join  (cost=1183.76..2009.81 rows=75 width=264) (actual time=73.376..82.531 rows=5000.00 loops=1)
        Hash Cond: ((w.kampanya_id = d.kampanya_id) AND (w.veri_tarihi = (a.date_to - 7)))
        Buffers: shared hit=270 read=46, temp read=58 written=127
        ->  CTE Scan on daily w  (cost=0.00..299.60 rows=14980 width=76) (actual time=0.001..1.204 rows=15000.00 loops=1)
              Storage: Memory  Maximum Storage: 1066kB
        ->  Hash  (cost=1182.63..1182.63 rows=75 width=140) (actual time=73.334..73.337 rows=5000.00 loops=1)
              Buckets: 8192 (originally 1024)  Batches: 1 (originally 1)  Memory Usage: 395kB
              Buffers: shared hit=270 read=46, temp read=58 written=127
              ->  Hash Right Join  (cost=358.45..1182.63 rows=75 width=140) (actual time=67.681..71.928 rows=5000.00 loops=1)
                    Hash Cond: ((y.kampanya_id = d.kampanya_id) AND (y.veri_tarihi = (a.date_to - 1)))
                    Buffers: shared hit=270 read=46, temp read=58 written=127
                    ->  CTE Scan on daily y  (cost=0.00..299.60 rows=14980 width=76) (actual time=0.001..1.120 rows=15000.00 loops=1)
                          Storage: Memory  Maximum Storage: 1066kB
                    ->  Hash  (cost=357.33..357.33 rows=75 width=76) (actual time=67.651..67.654 rows=5000.00 loops=1)
                          Buckets: 8192 (originally 1024)  Batches: 1 (originally 1)  Memory Usage: 338kB
                          Buffers: shared hit=270 read=46, temp read=58 written=127
                          ->  Nested Loop  (cost=0.03..357.33 rows=75 width=76) (actual time=50.674..66.168 rows=5000.00 loops=1)
                                Buffers: shared hit=270 read=46, temp read=58 written=127
                                ->  CTE Scan on date_anchor a  (cost=0.00..0.02 rows=1 width=4) (actual time=15.167..15.168 rows=1.00 loops=1)
                                      Storage: Memory  Maximum Storage: 17kB
                                      Buffers: shared hit=54 read=46
                                ->  Hash Join  (cost=0.03..356.56 rows=75 width=72) (actual time=35.502..50.289 rows=5000.00 loops=1)
                                      Hash Cond: (d.veri_tarihi = a_1.date_to)
                                      Buffers: shared hit=216, temp read=58 written=127
                                      ->  CTE Scan on daily d  (cost=0.00..299.60 rows=14980 width=76) (actual time=22.787..48.031 rows=15000.00 loops=1)
                                            Storage: Memory  Maximum Storage: 1066kB
                                            Buffers: shared hit=216, temp read=58 written=127
                                      ->  Hash  (cost=0.02..0.02 rows=1 width=4) (actual time=0.005..0.006 rows=1.00 loops=1)
                                            Buckets: 1024  Batches: 1  Memory Usage: 9kB
                                            ->  CTE Scan on date_anchor a_1  (cost=0.00..0.02 rows=1 width=4) (actual time=0.001..0.001 rows=1.00 loops=1)
                                                  Storage: Memory  Maximum Storage: 17kB
Planning:
  Buffers: shared hit=4490
Planning Time: 118.182 ms
Execution Time: 101.624 ms
```

### MARKA_TOP_5 (`136.29 ms` → `96.70 ms`, **1.41x**)

#### Eski Yapı (`ESKI`)
```text
Incremental Sort  (cost=95333.35..95627.28 rows=5000 width=207) (actual time=134.257..135.150 rows=250.00 loops=1)
  Sort Key: campaign_spend.marka_kodu, (row_number() OVER w1)
  Presorted Key: campaign_spend.marka_kodu
  Full-sort Groups: 8  Sort Method: quicksort  Average Memory: 31kB  Peak Memory: 31kB
  Buffers: shared hit=23746
  ->  WindowAgg  (cost=95332.21..95444.68 rows=5000 width=207) (actual time=134.077..134.999 rows=250.00 loops=1)
        Window: w1 AS (PARTITION BY campaign_spend.marka_kodu ORDER BY campaign_spend.toplam_harcama, campaign_spend.kampanya_kodu ROWS UNBOUNDED PRECEDING)
        Run Condition: (row_number() OVER w1 <= 5)
        Storage: Memory  Maximum Storage: 17kB
        Buffers: shared hit=23740
        ->  Sort  (cost=95332.18..95344.68 rows=5000 width=199) (actual time=134.049..134.347 rows=5000.00 loops=1)
              Sort Key: campaign_spend.marka_kodu, campaign_spend.toplam_harcama DESC, campaign_spend.kampanya_kodu
              Sort Method: quicksort  Memory: 1042kB
              Buffers: shared hit=23740
              ->  Subquery Scan on campaign_spend  (cost=94949.99..95024.99 rows=5000 width=199) (actual time=124.746..127.983 rows=5000.00 loops=1)
                    Buffers: shared hit=23737
                    ->  HashAggregate  (cost=94949.99..95024.99 rows=5000 width=199) (actual time=124.744..127.376 rows=5000.00 loops=1)
                          Group Key: b.kampanya_kodu
                          Batches: 1  Memory Usage: 4241kB
                          Buffers: shared hit=23737
                          ->  Hash Join  (cost=22854.22..94558.10 rows=39189 width=151) (actual time=64.278..95.988 rows=45000.00 loops=1)
                                Hash Cond: (g.kampanya_kodu = b.kampanya_kodu)
                                Buffers: shared hit=23737
                                ->  Bitmap Heap Scan on legacy_kampanya_gunluk g  (cost=22562.72..94163.60 rows=39205 width=89) (actual time=62.527..72.636 rows=45200.00 loops=1)
                                      Recheck Cond: ((veri_tarihi >= (CURRENT_DATE - 9)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                      Heap Blocks: exact=1110
                                      Buffers: shared hit=23558
                                      ->  Bitmap Index Scan on unq_legacy_kampanya_tarih  (cost=0.00..22552.92 rows=39205 width=0) (actual time=62.343..62.343 rows=45450.00 loops=1)
                                            Index Cond: ((veri_tarihi >= (CURRENT_DATE - 9)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                            Index Searches: 5001
                                            Buffers: shared hit=22448
                                ->  Hash  (cost=229.00..229.00 rows=5000 width=127) (actual time=1.719..1.719 rows=5000.00 loops=1)
                                      Buckets: 8192  Batches: 1  Memory Usage: 843kB
                                      Buffers: shared hit=179
                                      ->  Seq Scan on legacy_kampanya_bilgi b  (cost=0.00..229.00 rows=5000 width=127) (actual time=0.016..0.822 rows=5000.00 loops=1)
                                            Buffers: shared hit=179
Planning:
  Buffers: shared hit=260
Planning Time: 3.600 ms
Execution Time: 136.295 ms
```

#### Yeni 3NF Şema (`YENI`)
```text
Sort  (cost=25801.28..25913.80 rows=45006 width=187) (actual time=95.639..95.660 rows=250.00 loops=1)
  Sort Key: campaign_spend.marka_adi, (row_number() OVER w1)
  Sort Method: quicksort  Memory: 57kB
  Buffers: shared hit=802
  ->  WindowAgg  (cost=17155.69..18168.31 rows=45006 width=187) (actual time=94.566..95.340 rows=250.00 loops=1)
        Window: w1 AS (PARTITION BY campaign_spend.marka_id ORDER BY campaign_spend.toplam_harcama, campaign_spend.kampanya_id ROWS UNBOUNDED PRECEDING)
        Run Condition: (row_number() OVER w1 <= 5)
        Storage: Memory  Maximum Storage: 17kB
        Buffers: shared hit=799
        ->  Sort  (cost=17155.67..17268.19 rows=45006 width=179) (actual time=94.545..94.815 rows=5000.00 loops=1)
              Sort Key: campaign_spend.marka_id, campaign_spend.toplam_harcama DESC, campaign_spend.kampanya_id
              Sort Method: quicksort  Memory: 790kB
              Buffers: shared hit=799
              ->  Subquery Scan on campaign_spend  (cost=6138.24..9676.70 rows=45006 width=179) (actual time=37.106..89.400 rows=5000.00 loops=1)
                    Buffers: shared hit=796
                    ->  GroupAggregate  (cost=6138.24..9676.70 rows=45006 width=179) (actual time=37.105..88.642 rows=5000.00 loops=1)
                          Group Key: k.kampanya_id, m.ad, p.ad
                          Buffers: shared hit=796
                          ->  Incremental Sort  (cost=6138.24..8214.00 rows=45006 width=105) (actual time=37.062..65.230 rows=45000.00 loops=1)
                                Sort Key: k.kampanya_id, m.ad, p.ad
                                Presorted Key: k.kampanya_id
                                Full-sort Groups: 1250  Sort Method: quicksort  Average Memory: 29kB  Peak Memory: 29kB
                                Buffers: shared hit=796
                                ->  Merge Join  (cost=6137.96..6838.01 rows=45006 width=105) (actual time=37.009..48.466 rows=45000.00 loops=1)
                                      Merge Cond: (k.kampanya_id = g.kampanya_id)
                                      Buffers: shared hit=796
                                      ->  Sort  (cost=580.20..592.70 rows=5000 width=83) (actual time=8.251..8.541 rows=5000.00 loops=1)
                                            Sort Key: k.kampanya_id
                                            Sort Method: quicksort  Memory: 713kB
                                            Buffers: shared hit=158
                                            ->  Hash Join  (cost=10.69..273.00 rows=5000 width=83) (actual time=0.229..6.122 rows=5000.00 loops=1)
                                                  Hash Cond: (h.platform_id = p.platform_id)
                                                  Buffers: shared hit=158
                                                  ->  Hash Join  (cost=9.62..240.27 rows=5000 width=75) (actual time=0.169..4.870 rows=5000.00 loops=1)
                                                        Hash Cond: (h.marka_id = m.marka_id)
                                                        Buffers: shared hit=157
                                                        ->  Hash Join  (cost=7.50..223.90 rows=5000 width=66) (actual time=0.120..3.495 rows=5000.00 loops=1)
                                                              Hash Cond: (k.hesap_id = h.hesap_id)
                                                              Buffers: shared hit=156
                                                              ->  Seq Scan on kampanya k  (cost=0.00..203.00 rows=5000 width=64) (actual time=0.016..0.976 rows=5000.00 loops=1)
                                                                    Buffers: shared hit=153
                                                              ->  Hash  (cost=5.00..5.00 rows=200 width=18) (actual time=0.081..0.081 rows=200.00 loops=1)
                                                                    Buckets: 1024  Batches: 1  Memory Usage: 19kB
                                                                    Buffers: shared hit=3
                                                                    ->  Seq Scan on reklam_hesabi h  (cost=0.00..5.00 rows=200 width=18) (actual time=0.014..0.044 rows=200.00 loops=1)
                                                                          Buffers: shared hit=3
                                                        ->  Hash  (cost=1.50..1.50 rows=50 width=17) (actual time=0.040..0.041 rows=50.00 loops=1)
                                                              Buckets: 1024  Batches: 1  Memory Usage: 11kB
                                                              Buffers: shared hit=1
                                                              ->  Seq Scan on marka m  (cost=0.00..1.50 rows=50 width=17) (actual time=0.018..0.023 rows=50.00 loops=1)
                                                                    Buffers: shared hit=1
                                                  ->  Hash  (cost=1.03..1.03 rows=3 width=12) (actual time=0.046..0.046 rows=3.00 loops=1)
                                                        Buckets: 1024  Batches: 1  Memory Usage: 9kB
                                                        Buffers: shared hit=1
                                                        ->  Seq Scan on platform p  (cost=0.00..1.03 rows=3 width=12) (actual time=0.034..0.035 rows=3.00 loops=1)
                                                              Buffers: shared hit=1
                                      ->  Sort  (cost=5557.74..5670.26 rows=45006 width=30) (actual time=28.738..31.082 rows=45000.00 loops=1)
                                            Sort Key: g.kampanya_id
                                            Sort Method: quicksort  Memory: 3475kB
                                            Buffers: shared hit=638
                                            ->  Append  (cost=0.30..2079.27 rows=45006 width=30) (actual time=0.171..16.178 rows=45000.00 loops=1)
                                                  Buffers: shared hit=638
                                                  Subplans Removed: 49
                                                  ->  Index Scan using p_kampanya_metrik_2026_12_veri_tarihi_idx on p_kampanya_metrik_2026_12 g_1  (cost=0.30..1654.44 rows=44957 width=30) (actual time=0.151..12.522 rows=45000.00 loops=1)
                                                        Index Cond: ((veri_tarihi >= (CURRENT_DATE - 9)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                                        Index Searches: 1
                                                        Buffers: shared hit=638
Planning:
  Buffers: shared hit=4775
Planning Time: 128.824 ms
Execution Time: 96.705 ms
```

### HIERARCHICAL_DRILLDOWN (`15615.34 ms` → `2700.06 ms`, **5.78x**)

#### Eski Yapı (`ESKI`)
```text
Incremental Sort  (cost=473712.02..656096.08 rows=227951 width=1250) (actual time=14819.544..15599.447 rows=30250.00 loops=1)
  Sort Key: b.marka_kodu, (CASE WHEN (GROUPING(b.hesap_kodu) = 1) THEN NULL::character varying ELSE b.hesap_kodu END) NULLS FIRST, (CASE WHEN (GROUPING(b.kampanya_kodu) = 1) THEN NULL::text ELSE max((b.kampanya_adi)::text) END) NULLS FIRST, (CASE WHEN (GROUPING(g.reklam_grubu_kodu) = 1) THEN NULL::text ELSE max((g.reklam_grubu_adi)::text) END) NULLS FIRST
  Presorted Key: b.marka_kodu
  Full-sort Groups: 50  Sort Method: quicksort  Average Memory: 45kB  Peak Memory: 45kB
  Pre-sorted Groups: 50  Sort Method: quicksort  Average Memory: 215kB  Peak Memory: 215kB
  Buffers: shared hit=509 read=220630 dirtied=133964 written=108091, temp read=6211 written=6224
  ->  GroupAggregate  (cost=470048.07..514617.53 rows=227951 width=1250) (actual time=14803.503..15519.144 rows=30250.00 loops=1)
        Group Key: b.marka_kodu, b.hesap_kodu, b.kampanya_kodu, g.reklam_grubu_kodu
        Group Key: b.marka_kodu, b.hesap_kodu, b.kampanya_kodu
        Group Key: b.marka_kodu, b.hesap_kodu
        Group Key: b.marka_kodu
        Buffers: shared hit=509 read=220630 dirtied=133964 written=108091, temp read=6211 written=6224
        ->  Gather Merge  (cost=470048.07..495950.33 rows=222401 width=2018) (actual time=14803.417..15110.683 rows=225000.00 loops=1)
              Workers Planned: 2
              Workers Launched: 2
              Buffers: shared hit=509 read=220630 dirtied=133964 written=108091, temp read=6211 written=6224
              ->  Sort  (cost=469048.04..469279.71 rows=92667 width=2018) (actual time=14739.906..14852.024 rows=75000.00 loops=3)
                    Sort Key: b.marka_kodu, b.hesap_kodu, b.kampanya_kodu, g.reklam_grubu_kodu
                    Sort Method: external merge  Disk: 18184kB
                    Buffers: shared hit=509 read=220630 dirtied=133964 written=108091, temp read=6211 written=6224
                    Worker 0:  Sort Method: external merge  Disk: 15384kB
                    Worker 1:  Sort Method: external merge  Disk: 16120kB
                    ->  Hash Join  (cost=291.50..299234.12 rows=92667 width=2018) (actual time=13914.803..14474.418 rows=75000.00 loops=3)
                          Hash Cond: (g.kampanya_kodu = b.kampanya_kodu)
                          Buffers: shared hit=479 read=220630 dirtied=133964 written=108091
                          ->  Parallel Seq Scan on legacy_reklam_grubu_gunluk g  (cost=0.00..298699.06 rows=92704 width=759) (actual time=13907.582..14425.534 rows=75000.00 loops=3)
                                Filter: ((veri_tarihi >= (CURRENT_DATE - 9)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                Rows Removed by Filter: 2425000
                                Buffers: shared hit=124 read=220451 dirtied=133964 written=107929
                          ->  Hash  (cost=229.00..229.00 rows=5000 width=1389) (actual time=7.151..7.152 rows=5000.00 loops=3)
                                Buckets: 8192  Batches: 1  Memory Usage: 1204kB
                                Buffers: shared hit=355 read=179 written=162
                                ->  Seq Scan on legacy_kampanya_bilgi b  (cost=0.00..229.00 rows=5000 width=1389) (actual time=0.609..4.733 rows=5000.00 loops=3)
                                      Buffers: shared hit=355 read=179 written=162
Planning:
  Buffers: shared hit=198 read=2
Planning Time: 4.962 ms
Execution Time: 15615.344 ms
```

#### Yeni 3NF Şema (`YENI`)
```text
Incremental Sort  (cost=22299.75..22414.23 rows=9157 width=1836) (actual time=1250.587..2670.921 rows=30250.00 loops=1)
  Sort Key: m.ad, (CASE WHEN (GROUPING(h.hesap_id) = 1) THEN NULL::text ELSE max((h.ad)::text) END) NULLS FIRST, (CASE WHEN (GROUPING(k.kampanya_id) = 1) THEN NULL::text ELSE max((k.kampanya_adi)::text) END) NULLS FIRST, (CASE WHEN (GROUPING(rg.reklam_grubu_id) = 1) THEN NULL::text ELSE max((rg.ad)::text) END) NULLS FIRST
  Presorted Key: m.ad
  Full-sort Groups: 50  Sort Method: quicksort  Average Memory: 46kB  Peak Memory: 46kB
  Pre-sorted Groups: 50  Sort Method: quicksort  Average Memory: 231kB  Peak Memory: 242kB
  Buffers: shared hit=39845 read=3525 written=2525, temp read=5625 written=5638
  CTE params
    ->  Result  (cost=0.00..0.01 rows=1 width=8) (actual time=0.001..0.001 rows=1.00 loops=1)
  InitPlan 2
    ->  CTE Scan on params  (cost=0.00..0.02 rows=1 width=8) (actual time=0.004..0.004 rows=1.00 loops=1)
          Storage: Memory  Maximum Storage: 17kB
  InitPlan 3
    ->  CTE Scan on params params_1  (cost=0.00..0.02 rows=1 width=8) (never executed)
          Storage: Memory  Maximum Storage: 17kB
  ->  GroupAggregate  (cost=13651.70..14403.14 rows=9157 width=1836) (actual time=1227.085..2557.420 rows=30250.00 loops=1)
        Group Key: m.ad, m.marka_id, h.hesap_id, h.ad, k.kampanya_id, k.kampanya_adi, rg.reklam_grubu_id, rg.ad
        Group Key: m.ad, m.marka_id, h.hesap_id, h.ad, k.kampanya_id, k.kampanya_adi
        Group Key: m.ad, m.marka_id, h.hesap_id, h.ad
        Group Key: m.ad, m.marka_id
        Buffers: shared hit=39842 read=3525 written=2525, temp read=5625 written=5638
        ->  Sort  (cost=13651.70..13662.90 rows=4478 width=1632) (actual time=1226.968..2020.879 rows=225000.00 loops=1)
              Sort Key: m.ad, m.marka_id, h.hesap_id, h.ad, k.kampanya_id, k.kampanya_adi, rg.reklam_grubu_id, rg.ad
              Sort Method: external merge  Disk: 45000kB
              Buffers: shared hit=39842 read=3525 written=2525, temp read=5625 written=5638
              ->  Hash Right Join  (cost=106.87..10209.14 rows=4478 width=1632) (actual time=100.108..420.264 rows=225000.00 loops=1)
                    Hash Cond: (g.reklam_grubu_id = rg.reklam_grubu_id)
                    Buffers: shared hit=39839 read=3525 written=2525
                    ->  Append  (cost=0.00..9214.15 rows=224891 width=34) (actual time=0.783..187.027 rows=225000.00 loops=1)
                          Buffers: shared read=2960 written=2126
                          Subplans Removed: 49
                          ->  Index Scan using p_reklam_grubu_metrik_2026_12_veri_tarihi_idx on p_reklam_grubu_metrik_2026_12 g_1  (cost=0.30..8005.15 rows=224842 width=34) (actual time=0.764..167.107 rows=225000.00 loops=1)
                                Index Cond: ((veri_tarihi >= (CURRENT_DATE - 9)) AND (veri_tarihi <= (CURRENT_DATE - 1)))
                                Index Searches: 1
                                Buffers: shared read=2960 written=2126
                    ->  Hash  (cost=100.62..100.62 rows=500 width=1588) (actual time=99.293..99.297 rows=25000.00 loops=1)
                          Buckets: 32768 (originally 1024)  Batches: 1 (originally 1)  Memory Usage: 5248kB
                          Buffers: shared hit=39839 read=565 written=399
                          ->  Nested Loop  (cost=2.21..100.62 rows=500 width=1588) (actual time=0.391..83.555 rows=25000.00 loops=1)
                                Buffers: shared hit=39839 read=565 written=399
                                ->  Nested Loop  (cost=1.92..24.12 rows=100 width=1064) (actual time=0.325..13.251 rows=5000.00 loops=1)
                                      Buffers: shared hit=5244 read=160 written=124
                                      ->  Hash Join  (cost=1.64..7.21 rows=4 width=540) (actual time=0.244..0.665 rows=200.00 loops=1)
                                            Hash Cond: (h.marka_id = m.marka_id)
                                            Buffers: shared hit=3 read=1 written=1
                                            ->  Seq Scan on reklam_hesabi h  (cost=0.00..5.00 rows=200 width=282) (actual time=0.169..0.323 rows=200.00 loops=1)
                                                  Buffers: shared hit=2 read=1 written=1
                                            ->  Hash  (cost=1.62..1.62 rows=1 width=274) (actual time=0.058..0.059 rows=50.00 loops=1)
                                                  Buckets: 1024  Batches: 1  Memory Usage: 11kB
                                                  Buffers: shared hit=1
                                                  ->  Seq Scan on marka m  (cost=0.00..1.62 rows=1 width=274) (actual time=0.029..0.037 rows=50.00 loops=1)
                                                        Filter: (((InitPlan 2).col1 IS NULL) OR (marka_id = (InitPlan 3).col1))
                                                        Buffers: shared hit=1
                                      ->  Index Scan using ix_kampanya_hesap_durum on kampanya k  (cost=0.28..3.98 rows=25 width=540) (actual time=0.006..0.057 rows=25.00 loops=200)
                                            Index Cond: (hesap_id = h.hesap_id)
                                            Index Searches: 200
                                            Buffers: shared hit=5241 read=159 written=123
                                ->  Index Scan using ix_reklam_grubu_kampanya on reklam_grubu rg  (cost=0.29..0.72 rows=5 width=540) (actual time=0.007..0.013 rows=5.00 loops=5000)
                                      Index Cond: (kampanya_id = k.kampanya_id)
                                      Index Searches: 5000
                                      Buffers: shared hit=34595 read=405 written=275
Planning:
  Buffers: shared hit=4250 read=461 written=47
Planning Time: 154.528 ms
Execution Time: 2700.058 ms
```

