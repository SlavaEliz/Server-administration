#!/usr/bin/env bash
set -euo pipefail
DURATION=${1:-10}
[[ "$DURATION" =~ ^[1-9][0-9]*$ ]] || exit 1
exec bpftrace -e "BEGIN { printf(\"READY\\n\"); } tracepoint:sched:sched_process_exec /str(args->filename) == \"/usr/bin/true\"/ { @created = count(); } interval:s:$DURATION { exit(); }"
