#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
docker compose ps
echo
echo "Метрики напрямую с хоста:"
curl -fsS --max-time 5 http://127.0.0.1:9435/metrics | grep '^ebpf_syscalls_total{'

echo
echo "Проверка Prometheus (ожидание первого scrape до 30 секунд):"
for ((i=0; i<15; i++)); do
    if curl -fsS --max-time 2 --get 'http://127.0.0.1:9090/api/v1/query' \
        --data-urlencode 'query=up{job="ebpf"}' | /usr/bin/python3 -c \
        'import json,sys; d=json.load(sys.stdin); assert d["status"]=="success" and any(float(x["value"][1])==1 for x in d["data"]["result"])' 2>/dev/null; then
        echo "Prometheus: eBPF target UP"
        break
    fi
    if ((i==14)); then
        echo "Prometheus не получил метрики. Проверьте docker compose logs prometheus." >&2
        exit 1
    fi
    sleep 2
done

curl -fsS --max-time 5 --get 'http://127.0.0.1:9090/api/v1/query' \
    --data-urlencode 'query=ebpf_syscalls_total{job="ebpf"}' | /usr/bin/python3 -c '
import json,sys
d=json.load(sys.stdin)
assert d["status"] == "success"
rows=d["data"]["result"]
assert {x["metric"]["syscall"] for x in rows} == {"execve","openat"}
for row in rows:
    print(row["metric"]["syscall"], row["value"][1])
'
echo "Оба eBPF-счётчика доступны в Prometheus."
curl -fsS --max-time 5 http://127.0.0.1:3000/api/health
echo
echo "Dashboard: http://localhost:3000/d/ebpf-syscalls/"
