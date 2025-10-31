-- NAE Schema: vc (Venture Capital Domain Data)
-- Single PostgreSQL with schemas architecture

CREATE SCHEMA IF NOT EXISTS vc;

-- Startups table
CREATE TABLE vc.startups (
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
    is_active BOOLEAN DEFAULT TRUE,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW()
);

-- Funding rounds table
CREATE TABLE vc.funding_rounds (
    round_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    startup_id UUID REFERENCES vc.startups(startup_id) ON DELETE CASCADE,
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

-- Investors table
CREATE TABLE vc.investors (
    investor_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    investor_name VARCHAR(255) NOT NULL,
    investor_type VARCHAR(50) NOT NULL,
    portfolio_size_usd DECIMAL(15,2),
    investment_focus TEXT[],
    investment_stage_focus TEXT[],
    check_size_min DECIMAL(15,2),
    check_size_max DECIMAL(15,2),
    reputation_score DECIMAL(3,2),
    is_active BOOLEAN DEFAULT TRUE,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW()
);

-- Market benchmarks table
CREATE TABLE vc.market_benchmarks (
    benchmark_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    benchmark_name VARCHAR(255) NOT NULL,
    benchmark_type VARCHAR(50) NOT NULL,
    category VARCHAR(100) NOT NULL,
    metric_name VARCHAR(100) NOT NULL,
    metric_value DECIMAL(10,4) NOT NULL,
    metric_unit VARCHAR(20),
    data_source VARCHAR(100),
    time_period_start DATE NOT NULL,
    time_period_end DATE NOT NULL,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW()
);

-- Indexes
CREATE INDEX idx_vc_startups_industry ON vc.startups(industry, stage);
CREATE INDEX idx_vc_startups_active ON vc.startups(is_active) WHERE is_active = TRUE;
CREATE INDEX idx_vc_funding_rounds_startup ON vc.funding_rounds(startup_id);
CREATE INDEX idx_vc_funding_rounds_date ON vc.funding_rounds(round_date DESC);
CREATE INDEX idx_vc_investors_type ON vc.investors(investor_type);
CREATE INDEX idx_vc_investors_active ON vc.investors(is_active) WHERE is_active = TRUE;

-- Triggers
CREATE TRIGGER update_vc_startups_timestamp
    BEFORE UPDATE ON vc.startups
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_vc_funding_rounds_timestamp
    BEFORE UPDATE ON vc.funding_rounds
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_vc_investors_timestamp
    BEFORE UPDATE ON vc.investors
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

COMMENT ON SCHEMA vc IS 'Venture capital domain-specific data';
