#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

sudo -v
sudo /usr/bin/python3 -c 'from bcc import BPF; from prometheus_client import CollectorRegistry'
docker compose up -d
echo "Prometheus: http://localhost:9090"
echo "Grafana:    http://localhost:3000"
echo "Запускается eBPF-экспортёр на хосте. Оставьте терминал открытым."
echo "Для проверки откройте второй терминал и выполните ./scripts/check.sh."
exec sudo /usr/bin/python3 -u exporter/exporter.py
