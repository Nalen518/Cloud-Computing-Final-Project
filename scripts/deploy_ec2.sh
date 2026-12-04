#!/usr/bin/env bash
# Deploys the stock tracker on an EC2 instance (Amazon Linux 2023 or Ubuntu):
# installs Docker and Compose, adds swap on small instances, builds the api image,
# pushes it to ECR, and starts both services.
# Needs AWS credentials that can push to the ECR repository items-api
# (an instance role, or the lab session credentials in ~/.aws/credentials).
#
# Usage, in the repo folder on the instance:
#   bash scripts/deploy_ec2.sh                 # API on port 80
#   API_PORT=8080 bash scripts/deploy_ec2.sh   # API on port 8080
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
REPO_NAME="items-api"
# Port: from the environment, else from .env (written by deploy_ec2.sh), else 80.
API_PORT="${API_PORT:-$(sed -n 's/^API_PORT=//p' .env 2>/dev/null)}"
API_PORT="${API_PORT:-80}"

echo "== 1. Docker, Compose and Git =="
if command -v dnf >/dev/null; then
  sudo dnf install -y docker git >/dev/null
else
  sudo apt-get update -qq && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq docker.io git >/dev/null
fi
sudo systemctl enable --now docker
if ! sudo docker compose version >/dev/null 2>&1; then
  # Amazon Linux's docker package has no Compose plugin, so install the official binary.
  sudo mkdir -p /usr/local/lib/docker/cli-plugins
  sudo curl -fsSL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-$(uname -m)" \
    -o /usr/local/lib/docker/cli-plugins/docker-compose
  sudo chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
fi
sudo docker compose version

echo "== 1b. Swap (instances with less than 2 GB of memory) =="
if [ "$(free -m | awk '/Mem:/{print $2}')" -lt 1900 ] && ! sudo swapon --show | grep -q /swapfile; then
  # MySQL plus the image build can exceed 1 GB; swap prevents out-of-memory kills.
  sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile >/dev/null && sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
fi
free -m | head -3

echo "== 2. Settings (.env) =="
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCOUNT.dkr.ecr.$REGION.amazonaws.com"
IMAGE="$REGISTRY/$REPO_NAME:latest"
if [ ! -f .env ]; then
  cp .env.example .env
  # Random passwords, created on the instance only; .env is git-ignored.
  sed -i "s/^MYSQL_ROOT_PASSWORD=.*/MYSQL_ROOT_PASSWORD=$(python3 -c "import secrets; print(secrets.token_hex(16))")/" .env
  sed -i "s/^MYSQL_PASSWORD=.*/MYSQL_PASSWORD=$(python3 -c "import secrets; print(secrets.token_hex(16))")/" .env
  chmod 600 .env
  echo "Created .env with random passwords"
fi
sed -i "s|^API_IMAGE=.*|API_IMAGE=$IMAGE|" .env
grep -q "^API_PORT=" .env || echo "API_PORT=80" >> .env
sed -i "s|^API_PORT=.*|API_PORT=$API_PORT|" .env

echo "== 3. Build the api image and push it to ECR =="
aws ecr get-login-password --region "$REGION" | sudo docker login --username AWS --password-stdin "$REGISTRY"
sudo docker build -t "$IMAGE" app
sudo docker push "$IMAGE"

echo "== 4. Start both services =="
sudo docker compose up -d
sudo docker compose ps

echo "== 5. Health check =="
for _ in $(seq 1 30); do
  curl -fs "http://localhost:$API_PORT/health" && echo && break
  sleep 2
done
curl -fs "http://localhost:$API_PORT/health" >/dev/null || { echo "api is not healthy; check: sudo docker compose logs api"; exit 1; }
echo "Done. From your laptop: API_URL=http://<public IP>:$API_PORT bash scripts/test_api.sh"
echo "If you used lab session credentials, delete them now: rm ~/.aws/credentials"
