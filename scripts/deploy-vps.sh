#!/usr/bin/env bash
# Deploys the bot to the VPS without any CI.
# Run from the repository root inside WSL: bash scripts/deploy-vps.sh
# The VPS keeps its own .env, this script never overwrites it.
# Optional env vars: VPS_HOST, VPS_DIR, VPS_SSH_KEY.
set -euo pipefail

cd "$(dirname "$0")/.."

VPS_HOST="${VPS_HOST:-root@icemelter.app}"
VPS_DIR="${VPS_DIR:-/opt/utb}"
SSH_KEY="${VPS_SSH_KEY:-$HOME/.ssh/icemelter}"
SSH="ssh -i $SSH_KEY -o BatchMode=yes"

rsync -az --delete -e "$SSH" \
  --exclude='.venv' --exclude='.git' --exclude='.idea' --exclude='.junie' \
  --exclude='.env' --exclude='logs' --exclude='backups' \
  --exclude='__pycache__' --exclude='*.pyc' \
  --exclude='terraform' --exclude='traefik' \
  ./ "$VPS_HOST:$VPS_DIR/"

$SSH "$VPS_HOST" bash -s <<EOF
set -euo pipefail
cd "$VPS_DIR"
docker compose -f docker-compose-vps.yml build
docker compose -f docker-compose-vps.yml up -d
docker compose -f docker-compose-vps.yml run --rm bot alembic upgrade head
EOF

echo "Deploy finished. Watch logs with: $SSH $VPS_HOST 'docker logs -f utb-bot'"
