#!/bin/bash
# Train RL Agent for NAE-2

set -e

echo "========================================="
echo "    NAE-2 RL Agent Training"
echo "========================================="
echo ""

# Configuration
NUM_WORKERS=${NUM_WORKERS:-10}
EPISODES_PER_WORKER=${EPISODES_PER_WORKER:-1000}
USE_CURRICULUM=${USE_CURRICULUM:-false}
CHECKPOINT_DIR="/app/checkpoints"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Create checkpoint directory
mkdir -p "$CHECKPOINT_DIR"

# Step 1: Generate synthetic data
log_info "Step 1: Generating synthetic training data..."
curl -X POST "http://localhost:7001/rl/generate-data?target_samples=10000" \
    -H "Content-Type: application/json"

log_info "Waiting for data generation to complete..."
sleep 30

# Step 2: Start training
log_info "Step 2: Starting RL training..."
log_info "  - Workers: $NUM_WORKERS"
log_info "  - Episodes per worker: $EPISODES_PER_WORKER"
log_info "  - Total episodes: $((NUM_WORKERS * EPISODES_PER_WORKER))"
log_info "  - Curriculum learning: $USE_CURRICULUM"

curl -X POST "http://localhost:7001/rl/train" \
    -H "Content-Type: application/json" \
    -d "{
        \"num_workers\": $NUM_WORKERS,
        \"episodes_per_worker\": $EPISODES_PER_WORKER,
        \"use_curriculum\": $USE_CURRICULUM
    }"

log_info "Training started in background..."

# Step 3: Monitor training
log_info "Step 3: Monitoring training progress..."
echo ""

for i in {1..60}; do
    sleep 60
    
    echo "--- Minute $i ---"
    curl -s "http://localhost:7001/rl/stats" | jq '.'
    echo ""
done

# Step 4: Save final checkpoint
log_info "Step 4: Saving final checkpoint..."
curl -X POST "http://localhost:7001/rl/save-checkpoint?checkpoint_name=final" \
    -H "Content-Type: application/json"

log_info "Training completed!"
log_info "Checkpoint saved to: $CHECKPOINT_DIR/final.pt"

echo ""
echo "========================================="
echo "         Training Summary"
echo "========================================="
curl -s "http://localhost:7001/rl/stats" | jq '{
    requests_processed: .online_learning.requests_processed,
    updates_performed: .online_learning.updates_performed,
    avg_reward: .online_learning.avg_reward,
    buffer_size: .online_learning.buffer_size,
    training_steps: .agent.training_steps
}'

echo ""
log_info "To use the trained agent, restart the ai-engine service"
