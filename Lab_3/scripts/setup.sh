#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != Linux ]] || ! command -v apt-get >/dev/null; then
    echo "Требуется Linux Debian/Ubuntu с apt." >&2
    exit 1
fi

if ! docker compose version >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
    echo "Требуется запущенный Docker Engine и Docker Compose v2." >&2
    echo "Проверьте docker info и docker compose version от текущего пользователя." >&2
    exit 1
fi

sudo apt-get update
sudo apt-get install -y python3 python3-bpfcc python3-prometheus-client curl "linux-headers-$(uname -r)"
sudo /usr/bin/python3 -c 'from bcc import BPF; from prometheus_client import CollectorRegistry'
printf '\nЗависимости установлены. Запустите ./scripts/start.sh\n'
