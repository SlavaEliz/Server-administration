#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo 'Run as root'; exit 1; }
apt-get update
apt-get install -y bpftrace procps coreutils gawk git
mountpoint -q /sys/kernel/tracing || mount -t tracefs tracefs /sys/kernel/tracing
bpftrace -l 'tracepoint:sched:sched_process_exec' | grep -Fx 'tracepoint:sched:sched_process_exec'
