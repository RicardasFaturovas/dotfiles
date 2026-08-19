#!/usr/bin/env python3
"""Polls active herdr/claude panes and reports context-window usage as a herdr token badge.

Standalone process, not a Claude Code hook: reads local session transcripts under
~/.claude/projects and pushes "used/total (pct%)" via `herdr pane report-metadata`.

The real context-window size (200k, 967k on a 1M-context session, etc.) isn't visible
per-turn, so it's read from the most recent `/context` command output recorded in the
transcript ("Auto-compact window: NNNk tokens"). Until the user has run /context at
least once in a session, only the raw token count is shown (no denominator to trust).
"""
import json
import re
import subprocess
import sys
import time
from pathlib import Path

PROJECTS_DIR = Path.home() / ".claude" / "projects"
TAIL_CHUNK = 65536
ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
AUTOCOMPACT_RE = re.compile(r"Auto-compact window:\s*([\d.]+)k tokens")

context_window_cache = {}


def sanitize_cwd(cwd):
    return re.sub(r"[^A-Za-z0-9]", "-", cwd)


def run_herdr(*args):
    result = subprocess.run(["herdr", *args], capture_output=True, text=True, timeout=5)
    return result.stdout


def get_claude_agents():
    out = run_herdr("agent", "list")
    data = json.loads(out)
    agents = data.get("result", {}).get("agents", [])
    return [a for a in agents if a.get("agent") == "claude" and a.get("cwd")]


def latest_transcript(cwd):
    project_dir = PROJECTS_DIR / sanitize_cwd(cwd)
    if not project_dir.is_dir():
        return None
    candidates = [p for p in project_dir.glob("*.jsonl") if p.is_file()]
    if not candidates:
        return None
    return max(candidates, key=lambda p: p.stat().st_mtime)


def tail_lines(path, chunk_size=TAIL_CHUNK):
    with path.open("rb") as f:
        f.seek(0, 2)
        size = f.tell()
        f.seek(max(0, size - chunk_size))
        data = f.read()
    return data.decode("utf-8", errors="ignore").splitlines()[::-1]


def format_tokens(n):
    if n >= 1_000_000:
        return f"{n / 1_000_000:.1f}M".replace(".0M", "M")
    if n >= 1_000:
        return f"{n / 1_000:.1f}k".replace(".0k", "k")
    return str(n)


def latest_usage(path):
    for line in tail_lines(path):
        line = line.strip()
        if not line:
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        message = obj.get("message")
        if not isinstance(message, dict):
            continue
        usage = message.get("usage")
        if not usage:
            continue
        return (
            usage.get("input_tokens", 0)
            + usage.get("cache_creation_input_tokens", 0)
            + usage.get("cache_read_input_tokens", 0)
        )
    return None


def context_window_size(path):
    cached = context_window_cache.get(path)
    if cached is not None:
        return cached
    with path.open("r", encoding="utf-8", errors="ignore") as f:
        lines = f.readlines()
    for line in reversed(lines):
        if "Auto-compact window:" not in line:
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        content = obj.get("content")
        if not isinstance(content, str):
            continue
        match = AUTOCOMPACT_RE.search(ANSI_RE.sub("", content))
        if match:
            total = round(float(match.group(1)) * 1000)
            context_window_cache[path] = total
            return total
    return None


def status_string(path):
    used = latest_usage(path)
    if used is None:
        return None
    total = context_window_size(path)
    if total is None:
        return f"{format_tokens(used)} tokens"
    pct = max(0, min(100, round(used / total * 100)))
    return f"{format_tokens(used)}/{format_tokens(total)} ({pct}%)"


def report(pane_id, value, ttl_ms):
    run_herdr(
        "pane", "report-metadata", pane_id,
        "--source", "herdr:ctx",
        "--token", f"ctx={value}",
        "--ttl-ms", str(ttl_ms),
    )


def poll_once(ttl_ms):
    for agent in get_claude_agents():
        pane_id = agent["pane_id"]
        transcript = latest_transcript(agent["cwd"])
        if not transcript:
            continue
        try:
            value = status_string(transcript)
        except OSError:
            continue
        if value is None:
            continue
        report(pane_id, value, ttl_ms)


def main():
    interval = float(sys.argv[1]) if len(sys.argv) > 1 else 15.0
    ttl_ms = int(interval * 3 * 1000)
    while True:
        try:
            poll_once(ttl_ms)
        except Exception as exc:
            print(f"herdr-ctx-watcher: {type(exc).__name__}: {exc}", file=sys.stderr)
        time.sleep(interval)


if __name__ == "__main__":
    main()
