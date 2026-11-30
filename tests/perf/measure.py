#!/usr/bin/env python3
"""Measures the performance targets of PRD 9.1 with the real shelf binary on a populated library.

    measure.py --shelf BIN --library DIR [--tolerance 1.0] [--skip-reindex] [--semantic]

Every number is the wall time of a whole process, including its start. Targets (multiplied by --tolerance):
cold start < 150 ms, scan without changes < 3 s, search p95 < 100 ms (250 ms for very common words), initial index (reindex from the sidecars) < 15 min.
Prints a table and exits 1 if a target is missed. The M2 commands (organize as a dry run, tag list, dupes, trash empty
as a dry run) have no target in the PRD; their times are only printed, so that a regression stands out.
--semantic (the library must hold embeddings: shelf reindex --embeddings) adds the semantic search p95 (work < 300 ms,
chunk < 800 ms), once as a one-shot `shelf semantic` process (model load included; reported, no target) and once as a request to a running
`shelf mcp` server (model loaded). It runs before the reindex step, which drops the embeddings.
"""
import json
import argparse
import os
import re
import statistics
import subprocess
import sys
import time
import urllib.request

# Queries a person types: one to three words, most of them selective.
TYPICAL = [
    "event", "kubernetes", "architecture", "\"event sourcing\"", "author:smith", "tag:cloud", "lang:de",
    "protocol -sidecar", "title:handbook", "zug", "verteilte", "cluster node", "consensus", "queue", "stream*",
]
# Words that are in nearly every passage of the synthetic books (and, in real books, stop words): FTS5 has to score
# a large share of the index before it can pick the best passages.
COMMON = ["the", "data", "system*", "year:>2010 data", "format:pdf network"]


def run(shelf, args):
    start = time.perf_counter()
    result = subprocess.run([shelf, *args], capture_output=True, text=True)
    elapsed = time.perf_counter() - start
    return elapsed, result


def p95(values):
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, int(len(ordered) * 0.95 + 0.9999) - 1)]


SEMANTIC = [
    "Bücher über Messaging zwischen Microservices", "event sourcing", "verteilte Systeme Konsens",
    "kubernetes cluster operations", "Datenbank Replikation", "stream processing", "Architektur Muster",
    "how to scale a queue",
]


def mcp_latencies(shelf, library, level, runs):
    """Milliseconds per semantic_search request to one running server; the first request (model load) is left out."""
    server = subprocess.Popen([shelf, "mcp", "--library", library], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, text=True, bufsize=1)

    def call(number, method, params=None):
        server.stdin.write(json.dumps({"jsonrpc": "2.0", "id": number, "method": method, "params": params or {}}) + "\n")
        server.stdin.flush()
        while True:
            reply = json.loads(server.stdout.readline())
            if reply.get("id") == number:
                return reply

    try:
        call(1, "initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "measure", "version": "1"}})
        server.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
        values = []
        for i in range(runs + 1):
            start = time.perf_counter()
            call(10 + i, "tools/call", {"name": "semantic_search", "arguments": {"query": f"{SEMANTIC[i % len(SEMANTIC)]} {i}", "level": level}})
            values.append((time.perf_counter() - start) * 1000)
        return values[1:]
    finally:
        server.stdin.close()
        server.wait(timeout=30)


def get(url, headers=None):
    """Seconds and body of one request on a connection of its own (a browser opening the page does the same)."""
    start = time.perf_counter()
    request = urllib.request.Request(url, headers=headers or {})
    with urllib.request.urlopen(request, timeout=60) as response:
        body = response.read()
    return time.perf_counter() - start, body


def resident_mb(pid):
    out = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
    return int(out) / 1024


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--shelf", required=True)
    parser.add_argument("--library", required=True)
    parser.add_argument("--tolerance", type=float, default=1.0, help="factor applied to every target (shared CI runners)")
    parser.add_argument("--skip-reindex", action="store_true")
    parser.add_argument("--semantic", action="store_true", help="also measure semantic search (needs embeddings)")
    parser.add_argument("--search-runs", type=int, default=200)
    args = parser.parse_args()
    lib = ["--library", args.library]
    rows = []

    def check(name, value, limit, unit):
        limit *= args.tolerance
        ok = value < limit
        rows.append((name, value, limit, unit, ok))

    # cold start: a fresh process each time, no library involved
    times = [run(args.shelf, ["--version"])[0] for _ in range(30)]
    check("cold start (median of 30, --version)", statistics.median(times) * 1000, 150, "ms")

    # scan without changes
    run(args.shelf, ["scan", *lib])  # settle: first scan may touch records
    scans = []
    for _ in range(3):
        elapsed, result = run(args.shelf, ["scan", *lib])
        if result.returncode != 0:
            print(result.stderr, file=sys.stderr)
            return 1
        scans.append(elapsed)
    check("scan without changes (median of 3)", statistics.median(scans), 3, "s")

    # search latency
    run(args.shelf, ["search", "data", *lib])  # warm the file cache like a user's second query

    def latencies(queries, runs):
        values = []
        for i in range(runs):
            elapsed, result = run(args.shelf, ["search", queries[i % len(queries)], *lib])
            if result.returncode not in (0, 2):
                print(result.stderr, file=sys.stderr)
                sys.exit(1)
            values.append(elapsed * 1000)
        return values

    typical = latencies(TYPICAL, args.search_runs)
    check(f"search p95 ({len(typical)} runs, {len(TYPICAL)} typical queries)", p95(typical), 100, "ms")
    rows.append(("search median, typical queries", statistics.median(typical), None, "ms", True))
    common = latencies(COMMON, max(40, args.search_runs // 5))
    check(f"search p95 ({len(common)} runs, {len(COMMON)} very common words)", p95(common), 250, "ms")

    # M2 commands: no target, the time is informative (dry runs and listings only; nothing is changed)
    for label, command in (
        ("organize, dry run (whole library)", ["organize"]),
        ("tag list", ["tag", "list"]),
        ("dupes (list)", ["dupes"]),
        ("trash empty, dry run", ["trash", "empty"]),
    ):
        elapsed, result = run(args.shelf, [*command, *lib])
        if result.returncode != 0:
            print(result.stderr, file=sys.stderr)
            return 1
        rows.append((label, elapsed, None, "s", True))


    if args.semantic:
        for level, flags, limit in (("work", [], 300), ("chunk", ["--chunks"], 800)):
            one_shot = []
            for i in range(40):
                elapsed, result = run(args.shelf, ["semantic", SEMANTIC[i % len(SEMANTIC)], *flags, *lib])
                if result.returncode != 0:
                    print(result.stderr, file=sys.stderr)
                    return 1
                one_shot.append(elapsed * 1000)
            # The model (470 MB) is read and set up on every start: about 0.45 s, whatever the query. Only a process that
            # stays up (mcp, later serve) can meet the targets; the one-shot time is reported (ADR 0014).
            rows.append((f"semantic {level} p95, one-shot process (40 runs)", p95(one_shot), None, "ms", True))
            running = mcp_latencies(args.shelf, args.library, level, 40)
            check(f"semantic {level} p95, running mcp server (40 runs)", p95(running), limit, "ms")

    # initial index from the sidecars
    if not args.skip_reindex:
        database = os.path.join(args.library, ".shelf", "index.db")
        for suffix in ("", "-wal", "-shm"):
            if os.path.exists(database + suffix):
                os.remove(database + suffix)
        elapsed, result = run(args.shelf, ["reindex", *lib])
        if result.returncode != 0:
            print(result.stderr, file=sys.stderr)
            return 1
        check("initial index (reindex)", elapsed / 60, 15, "min")

    failed = False
    for name, value, limit, unit, ok in rows:
        target = "" if limit is None else f"  target < {limit:g} {unit}  {'ok' if ok else 'MISSED'}"
        print(f"{name:<48} {value:>9.2f} {unit}{target}")
        failed |= not ok
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
