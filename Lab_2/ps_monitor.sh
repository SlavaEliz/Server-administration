#!/usr/bin/env bash
set -euo pipefail
DURATION=${1:-10}
INTERVAL=${2:-0.1}
TARGET=${3:-/usr/bin/true}
declare -A SEEN=()
SECONDS=0
while (( SECONDS < DURATION )); do
    while read -r PID ARGS; do
        [[ "$ARGS" == \[*\] ]] && continue
        [[ "$ARGS" == "$TARGET" ]] || continue
        SEEN[$PID]=1
    done < <(ps -e -o pid=,args=)
    sleep "$INTERVAL"
done
echo "PS_COUNT=${#SEEN[@]}"
