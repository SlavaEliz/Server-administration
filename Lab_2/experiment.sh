#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID -eq 0 ]] || { echo 'Run as root'; exit 1; }
mkdir -p results
BPF_PID= PS_PID=
cleanup() {
    for pid in "$BPF_PID" "$PS_PID"; do
        if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || :; fi
    done
}
trap cleanup EXIT
trap 'exit 130' INT TERM
bash bpf_monitor.sh 10 > results/bpftrace.txt 2>&1 &
BPF_PID=$!
for ((i=0; i<200; i++)); do
    grep -qx READY results/bpftrace.txt && break
    kill -0 "$BPF_PID" 2>/dev/null || { cat results/bpftrace.txt; exit 1; }
    sleep 0.1
done
grep -qx READY results/bpftrace.txt || { echo 'Tracer readiness timeout'; exit 1; }
bash ps_monitor.sh 10 0.1 /usr/bin/true > results/ps.txt &
PS_PID=$!
sleep 0.5
bash workload.sh 7 > results/workload.txt
wait "$BPF_PID"; BPF_PID=
wait "$PS_PID"; PS_PID=
PS_COUNT=$(awk -F= '/^PS_COUNT=/ {print $2}' results/ps.txt)
BPF_COUNT=$(awk '/^@created:/ {print $2}' results/bpftrace.txt)
GENERATED=$(awk -F= '/^GENERATED_COUNT=/ {print $2}' results/workload.txt)
for n in "$PS_COUNT" "$BPF_COUNT" "$GENERATED"; do
    [[ "$n" =~ ^[0-9]+$ ]] || { echo 'Invalid or missing count; inspect results/'; exit 1; }
done
{
    echo "Kernel: $(uname -r)"
    echo 'Duration: 10 seconds; polling delay: 0.1 seconds'
    echo "Generated: $GENERATED"
    echo "PS detected: $PS_COUNT"
    echo "eBPF detected: $BPF_COUNT"
    if (( BPF_COUNT == GENERATED && PS_COUNT <= BPF_COUNT && BPF_COUNT > 0 )); then
        awk -v p="$PS_COUNT" -v b="$BPF_COUNT" 'BEGIN {printf "Missed by PS: %.2f%%\n",100*(b-p)/b}'
    else
        echo 'Counts inconsistent: repeat on an idle VM; percentage not calculated.'
    fi
} | tee results/summary.txt
