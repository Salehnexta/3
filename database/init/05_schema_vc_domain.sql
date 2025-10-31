-- This file is deprecated - VC schema is now in 04_schema_vc.sql
-- Single PostgreSQL with schemas: public, auth, vc
-- Keeping this file for backwards compatibility

-- No-op migration
DO $$ 
BEGIN
    RAISE NOTICE 'VC schema has been moved to 04_schema_vc.sql';
END $$;

CREATE TABLE vc_domain.startups (
    startup_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    company_name VARCHAR(255) NOT NULL,
    industry VARCHAR(100) NOT NULL,
    stage VARCHAR(50) NOT NULL,
    founded_year INTEGER,
    employee_count INTEGER,
    headquarters_location VARCHAR(255),
    website_url TEXT,
    description TEXT,
    total_funding_usd DECIMAL(15,2) DEFAULT 0.0,
    valuation_usd DECIMAL(15,2),
    last_valuation_date DATE,
    risk_score DECIMAL(3,2),
    growth_score DECIMAL(3,2),
    overall_score DECIMAL(3,2),
    data_freshness_days INTEGER DEFAULT 0,
    is_active BOOLEAN DEFAULT TRUE,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE vc_domain.funding_rounds (
    round_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    startup_id UUID REFERENCES vc_domain.startups(startup_id),
    round_type VARCHAR(50) NOT NULL,
    round_name VARCHAR(255),
    amount_raised_usd DECIMAL(15,2) NOT NULL,
    lead_investor VARCHAR(255),
    participating_investors TEXT[],
    round_date DATE NOT NULL,
    pre_money_valuation_usd DECIMAL(15,2),
    post_money_valuation_usd DECIMAL(15,2),
    equity_percentage DECIMAL(5,4),
    terms_summary TEXT,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW()
);

-- Indexes
CREATE INDEX idx_startups_industry ON vc_domain.startups(industry, stage);
CREATE INDEX idx_funding_rounds_startup ON vc_domain.funding_rounds(startup_id);
CREATE INDEX idx_funding_rounds_date ON vc_domain.funding_rounds(round_date DESC);

CREATE TRIGGER update_startups_timestamp
    BEFORE UPDATE ON vc_domain.startups
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();
