#!/usr/bin/env bash
set -euo pipefail
seconds="${1:-30}"
if [[ ! "$seconds" =~ ^[1-9][0-9]{0,2}$ ]] || (( seconds > 300 )); then
    echo "Использование: $0 [1–300 секунд]" >&2
    exit 1
fi
echo "Генерирую execve и openat в течение $seconds с (без записи на диск)..."
end=$((SECONDS + seconds))
while (( SECONDS < end )); do
    /bin/true
    /bin/cat /etc/os-release >/dev/null
    sleep 0.02
done
echo "Готово. Проверьте панели Grafana."
