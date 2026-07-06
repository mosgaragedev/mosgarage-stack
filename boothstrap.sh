#!/usr/bin/env bash
set -e

echo "🚀 Installing MosGarage Self-Healing Stack..."

# ----------------------------
# SYSTEM PREP
# ----------------------------
sudo apt update && sudo apt upgrade -y
sudo apt install -y curl git htop nvtop python3-pip

# ----------------------------
# INSTALL DOCKER (native WSL)
# ----------------------------
if ! command -v docker &> /dev/null; then
  curl -fsSL https://get.docker.com | sudo bash
  sudo usermod -aG docker $USER
fi

# ----------------------------
# INSTALL DOCKER COMPOSE
# ----------------------------
sudo apt install -y docker-compose-plugin

# ----------------------------
# NVIDIA GPU SUPPORT
# ----------------------------
if command -v nvidia-smi &> /dev/null; then
  echo "🔌 Installing NVIDIA Container Toolkit..."
  distribution=$(. /etc/os-release;echo $ID$VERSION_ID)
  curl -s -L https://nvidia.github.io/libnvidia-container/gpgkey | sudo apt-key add -
  curl -s -L https://nvidia.github.io/libnvidia-container/$distribution/libnvidia-container.list | sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list
  sudo apt update
  sudo apt install -y nvidia-container-toolkit
  sudo nvidia-ctk runtime configure
  sudo systemctl restart docker || true
fi

# ----------------------------
# STACK SETUP
# ----------------------------
mkdir -p ~/mosgarage-stack && cd ~/mosgarage-stack

cat <<EOF > docker-compose.yml
version: '3.8'

services:
  prometheus:
    image: prom/prometheus
    volumes:
      - ./monitoring/prometheus.yml:/etc/prometheus/prometheus.yml
    ports:
      - "9090:9090"

  grafana:
    image: grafana/grafana
    ports:
      - "3000:3000"

  cadvisor:
    image: gcr.io/cadvisor/cadvisor
    ports:
      - "8080:8080"

  node-exporter:
    image: prom/node-exporter
    ports:
      - "9100:9100"
EOF

mkdir -p monitoring

cat <<EOF > monitoring/prometheus.yml
global:
  scrape_interval: 5s

scrape_configs:
  - job_name: 'node'
    static_configs:
      - targets: ['node-exporter:9100']

  - job_name: 'cadvisor'
    static_configs:
      - targets: ['cadvisor:8080']
EOF

# ----------------------------
# CLEANUP SCRIPT
# ----------------------------
mkdir -p scripts

cat <<'EOF' > scripts/cleanup.sh
#!/usr/bin/env bash

echo "🧹 Running cleanup..."

docker system prune -af --volumes
sudo apt autoremove -y
sudo apt clean

# trim logs
sudo journalctl --vacuum-time=3d
EOF

chmod +x scripts/cleanup.sh

# ----------------------------
# WATCHDOG
# ----------------------------
cat <<'EOF' > scripts/watchdog.sh
#!/usr/bin/env bash

THRESHOLD=80

while true; do
  usage=$(free | awk '/Mem:/ {printf("%.0f"), $3/$2 * 100}')
  
  if [ "$usage" -gt "$THRESHOLD" ]; then
    echo "⚠️ High memory usage detected: $usage%"
    docker system prune -af --volumes
  fi

  sleep 60
done
EOF

chmod +x scripts/watchdog.sh

# ----------------------------
# START STACK
# ----------------------------
docker compose up -d

# ----------------------------
# CRON JOBS
# ----------------------------
(crontab -l 2>/dev/null; echo "0 3 * * * ~/mosgarage-stack/scripts/cleanup.sh") | crontab -

echo "✅ Stack deployed!"
echo "Grafana: http://localhost:3000"
echo "Prometheus: http://localhost:9090"
