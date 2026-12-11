CREATE EXTENSION IF NOT EXISTS pg_trgm;

CREATE INDEX IF NOT EXISTS ix_kampanya_adi_trgm
    ON public.kampanya USING GIN (kampanya_adi gin_trgm_ops);
