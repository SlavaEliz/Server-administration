#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
docker compose down
echo "Контейнеры остановлены. Для остановки экспортёра нажмите Ctrl+C в терминале start.sh."
echo "История Prometheus и данные Grafana сохранены в Docker volumes."
