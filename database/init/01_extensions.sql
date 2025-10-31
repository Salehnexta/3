-- NAE PostgreSQL Extensions and Functions
-- Executed first during database initialization

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Function: Calculate composite quality score
CREATE OR REPLACE FUNCTION calculate_quality_score(
    p_credibility DECIMAL,
    p_recency DECIMAL,
    p_source_type VARCHAR
) RETURNS DECIMAL AS $$
DECLARE
    v_source_weight DECIMAL;
BEGIN
    v_source_weight := CASE 
        WHEN p_source_type = 'academic' THEN 0.1
        WHEN p_source_type = 'official' THEN 0.08
        WHEN p_source_type = 'news' THEN 0.05
        ELSE 0.02
    END;
    
    RETURN (p_credibility * 0.6 + p_recency * 0.3 + v_source_weight);
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- Function: Auto-update timestamps
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Function: SHA-256 hash for content deduplication
CREATE OR REPLACE FUNCTION generate_content_hash(p_content TEXT)
RETURNS VARCHAR AS $$
BEGIN
    RETURN encode(digest(p_content, 'sha256'), 'hex');
END;
$$ LANGUAGE plpgsql IMMUTABLE;

COMMENT ON EXTENSION vector IS 'pgvector extension for embedding storage';
COMMENT ON EXTENSION pg_trgm IS 'Text search trigram indexing';
COMMENT ON EXTENSION pgcrypto IS 'Cryptographic functions';
COMMENT ON FUNCTION calculate_quality_score IS 'Weighted quality score calculation';
COMMENT ON FUNCTION update_updated_at_column IS 'Trigger function for automatic timestamp updates';
COMMENT ON FUNCTION generate_content_hash IS 'Generate SHA-256 hash for content deduplication';
