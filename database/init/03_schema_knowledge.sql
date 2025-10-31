-- NAE Schema: knowledge
-- Purpose: RAG documents, embeddings, citations

CREATE SCHEMA IF NOT EXISTS knowledge;

CREATE TABLE knowledge.documents (
    doc_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source VARCHAR(100) NOT NULL,
    external_id VARCHAR(255),
    title TEXT NOT NULL,
    authors TEXT[],
    abstract TEXT,
    content TEXT,
    language VARCHAR(10) DEFAULT 'en',
    domain VARCHAR(50) NOT NULL,
    specialty VARCHAR(50),
    quality_score DECIMAL(3,2) DEFAULT 0.0 CHECK (quality_score BETWEEN 0.0 AND 1.0),
    credibility_score DECIMAL(3,2) DEFAULT 0.0 CHECK (credibility_score BETWEEN 0.0 AND 1.0),
    recency_weight DECIMAL(3,2) DEFAULT 0.3,
    published_date DATE,
    url TEXT,
    license_type VARCHAR(50),
    is_active BOOLEAN DEFAULT TRUE,
    access_count INTEGER DEFAULT 0,
    citation_count INTEGER DEFAULT 0,
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW(),
    UNIQUE(source, external_id)
);

CREATE TABLE knowledge.doc_chunks (
    chunk_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    doc_id UUID NOT NULL REFERENCES knowledge.documents(doc_id) ON DELETE CASCADE,
    chunk_index INTEGER NOT NULL,
    content TEXT NOT NULL,
    content_hash VARCHAR(64),
    embedding VECTOR(1536),
    chunk_size INTEGER,
    chunk_type VARCHAR(20) DEFAULT 'text',
    metadata JSONB DEFAULT '{}',
    language_detected VARCHAR(10),
    relevance_score DECIMAL(3,2) DEFAULT 0.0,
    quality_validation_passed BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT NOW(),
    UNIQUE(doc_id, content_hash)
);

CREATE TABLE knowledge.citations (
    citation_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    answer_id UUID NOT NULL,
    doc_id UUID REFERENCES knowledge.documents(doc_id),
    chunk_id UUID REFERENCES knowledge.doc_chunks(chunk_id),
    confidence_score DECIMAL(3,2) NOT NULL,
    citation_type VARCHAR(20) NOT NULL,
    context_snippet TEXT,
    page_number INTEGER,
    line_number INTEGER,
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE knowledge.trusted_sources (
    source_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_name VARCHAR(255) NOT NULL UNIQUE,
    source_type VARCHAR(50) NOT NULL,
    domain VARCHAR(50) NOT NULL,
    credibility_rating DECIMAL(3,2) NOT NULL,
    last_verified_at TIMESTAMP,
    verification_status VARCHAR(20) DEFAULT 'pending',
    access_requirements JSONB DEFAULT '{}',
    rate_limits JSONB DEFAULT '{}',
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Indexes
CREATE INDEX idx_documents_domain ON knowledge.documents(domain, specialty);
CREATE INDEX idx_documents_source ON knowledge.documents(source);
CREATE INDEX idx_doc_chunks_doc_id ON knowledge.doc_chunks(doc_id);
CREATE INDEX idx_doc_chunks_embedding ON knowledge.doc_chunks 
USING ivfflat (embedding vector_cosine_ops) WITH (lists = 200);

CREATE TRIGGER update_documents_timestamp
    BEFORE UPDATE ON knowledge.documents
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();
