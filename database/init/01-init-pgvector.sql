-- Initialize pgvector extension and optimize for AI workloads
-- This script runs on first container startup

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

-- Create schema for AI/ML data
CREATE SCHEMA IF NOT EXISTS ai;

-- Grant permissions
GRANT USAGE ON SCHEMA ai TO nexta;
GRANT CREATE ON SCHEMA ai TO nexta;

-- Optimize for vector operations (session-level, shown as example)
-- Users should SET these per-session when doing vector operations:
-- SET maintenance_work_mem = '512MB';
-- SET work_mem = '128MB';
-- SET hnsw.ef_search = 100;

-- Create example vector table (if needed)
-- CREATE TABLE IF NOT EXISTS ai.embeddings (
--     id SERIAL PRIMARY KEY,
--     content TEXT NOT NULL,
--     embedding vector(1536),  -- OpenAI ada-002 dimension
--     metadata JSONB,
--     created_at TIMESTAMP DEFAULT NOW()
-- );

-- Create HNSW index for fast similarity search (when table has data)
-- CREATE INDEX ON ai.embeddings USING hnsw (embedding vector_cosine_ops);

-- Analyze for query planning
ANALYZE;
