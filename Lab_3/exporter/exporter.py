#!/usr/bin/env python3
"""Читает карту eBPF и отдаёт её через Prometheus HTTP exporter."""
import argparse
import logging
import signal
import threading
from pathlib import Path

from bcc import BPF
from prometheus_client import CollectorRegistry, start_http_server
from prometheus_client.core import CounterMetricFamily

SYSCALLS = ("execve", "openat")


class SyscallCollector:
    def __init__(self, table):
        self.table = table

    def collect(self):
        metric = CounterMetricFamily(
            "ebpf_syscalls_total",
            "Number of Linux syscall entry events since exporter start",
            labels=["syscall"],
        )
        for index, name in enumerate(SYSCALLS):
            value = self.table[self.table.Key(index)].value
            metric.add_metric([name], value)
        yield metric


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--listen", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=9435)
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")

    bpf = BPF(src_file=str(Path(__file__).with_name("syscalls.c")))
    for name in SYSCALLS:
        bpf.attach_tracepoint(tp=f"syscalls:sys_enter_{name}", fn_name=f"on_{name}")

    registry = CollectorRegistry()
    registry.register(SyscallCollector(bpf["syscall_counts"]))
    start_http_server(args.port, addr=args.listen, registry=registry)
    logging.info("eBPF tracepoints attached: %s", ", ".join(SYSCALLS))
    logging.info("Metrics: http://%s:%d/metrics", args.listen, args.port)
    stop = threading.Event()
    for sig in (signal.SIGINT, signal.SIGTERM):
        signal.signal(sig, lambda *_: stop.set())
    try:
        stop.wait()
    finally:
        bpf.cleanup()
        logging.info("eBPF probes detached")


if __name__ == "__main__":
    main()
