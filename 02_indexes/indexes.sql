CREATE INDEX IF NOT EXISTS ix_reklam_hesabi_marka
    ON public.reklam_hesabi USING BTREE (marka_id);
CREATE INDEX IF NOT EXISTS ix_reklam_hesabi_platform
    ON public.reklam_hesabi USING BTREE (platform_id);
CREATE INDEX IF NOT EXISTS ix_kampanya_hesap_durum
    ON public.kampanya USING BTREE (hesap_id, durum);
CREATE INDEX IF NOT EXISTS ix_reklam_grubu_kampanya
    ON public.reklam_grubu USING BTREE (kampanya_id);
CREATE INDEX IF NOT EXISTS ix_reklam_reklam_grubu
    ON public.reklam USING BTREE (reklam_grubu_id);
CREATE INDEX IF NOT EXISTS ix_kampanya_metrik_tarih_btree
    ON public.kampanya_gunluk_metrik USING BTREE (veri_tarihi);
CREATE INDEX IF NOT EXISTS ix_kampanya_metrik_tarih_brin
    ON public.kampanya_gunluk_metrik USING BRIN (veri_tarihi)
    WITH (pages_per_range = 64, autosummarize = on);
CREATE INDEX IF NOT EXISTS ix_grup_metrik_tarih_btree
    ON public.reklam_grubu_gunluk_metrik USING BTREE (veri_tarihi);
CREATE INDEX IF NOT EXISTS ix_grup_metrik_tarih_brin
    ON public.reklam_grubu_gunluk_metrik USING BRIN (veri_tarihi)
    WITH (pages_per_range = 64, autosummarize = on);
CREATE INDEX IF NOT EXISTS ix_kampanya_skor_tarih
    ON public.kampanya_gunluk_skor USING BTREE (veri_tarihi);
CREATE INDEX IF NOT EXISTS ix_aktarim_calistirma_baslangic
    ON public.aktarim_calistirma USING BTREE (baslangic DESC);
CREATE INDEX IF NOT EXISTS ix_aktarim_hatasi_calistirma
    ON public.aktarim_hatasi USING BTREE (calistirma_id, zaman DESC);
CREATE INDEX IF NOT EXISTS ix_bildirim_bekleyen
    ON public.bildirim_kuyrugu USING BTREE (olusturma_zamani)
    WHERE gonderim_durumu = 'BEKLIYOR';
