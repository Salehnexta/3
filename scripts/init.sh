#!/bin/bash
# NAE-2 Initialization Script
# Purpose: Set up environment and validate configuration

set -e

echo "======================================"
echo "NAE-2 System Initialization"
echo "======================================"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check prerequisites
echo -e "\n${YELLOW}[1/6] Checking prerequisites...${NC}"
command -v docker >/dev/null 2>&1 || { echo -e "${RED}Error: Docker is not installed${NC}" >&2; exit 1; }
command -v docker-compose >/dev/null 2>&1 || { echo -e "${RED}Error: Docker Compose is not installed${NC}" >&2; exit 1; }
echo -e "${GREEN}✓ Prerequisites met${NC}"

# Create .env file if not exists
echo -e "\n${YELLOW}[2/6] Setting up environment file...${NC}"
if [ ! -f .env ]; then
    echo -e "${YELLOW}Creating .env from .env.example...${NC}"
    cp .env.example .env
    echo -e "${RED}⚠ Please update .env with your API keys before continuing${NC}"
    exit 1
else
    echo -e "${GREEN}✓ .env file exists${NC}"
fi

# Validate .env file
echo -e "\n${YELLOW}[3/6] Validating environment configuration...${NC}"
source .env
if [ -z "$OPENAI_API_KEY" ] || [ "$OPENAI_API_KEY" = "sk-your-openai-key-here" ]; then
    echo -e "${RED}Error: OPENAI_API_KEY not configured${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Environment validated${NC}"

# Create necessary directories
echo -e "\n${YELLOW}[4/6] Creating directories...${NC}"
mkdir -p database/backups
mkdir -p specialization-packs/vc-advisor
mkdir -p logs
echo -e "${GREEN}✓ Directories created${NC}"

# Build Docker images
echo -e "\n${YELLOW}[5/6] Building Docker images...${NC}"
docker-compose build
echo -e "${GREEN}✓ Images built successfully${NC}"

# Initialize databases
echo -e "\n${YELLOW}[6/6] Starting database services...${NC}"
docker-compose up -d nae-postgres nae-auth-db nae-vc-db nae-redis
echo "Waiting for databases to be ready..."
sleep 15
echo -e "${GREEN}✓ Databases started${NC}"

echo -e "\n${GREEN}======================================"
echo "Initialization Complete!"
echo "======================================${NC}"
echo -e "\nNext steps:"
echo "1. Run: docker-compose up -d"
echo "2. Check status: docker-compose ps"
echo "3. View logs: docker-compose logs -f"
echo "4. Access services:"
echo "   - AI Engine: http://localhost:8000"
echo "   - Prometheus: http://localhost:9090"
echo "   - Grafana: http://localhost:3000"
