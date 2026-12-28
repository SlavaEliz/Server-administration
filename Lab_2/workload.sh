#!/usr/bin/env bash
set -euo pipefail
DURATION=${1:-7}
SECONDS=0
COUNT=0
while (( SECONDS < DURATION )); do
    /usr/bin/true
    COUNT=$((COUNT + 1))
done
echo "GENERATED_COUNT=$COUNT"
