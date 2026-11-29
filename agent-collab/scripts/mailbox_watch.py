#!/usr/bin/env python3
"""Block until an agent has unread mail, using no tokens while it waits. Reads the mailbox only.

Run as a background command, so the session is re-invoked when this exits:
  mailbox_watch.py --agent NAME [--thread ID] [--hours 8] [--db PATH]

Prints the unread message ids on arrival, or a STALLED line when the time limit passes.
"""
import argparse
import sqlite3
import time

DB = "/home/jim/.gemini/antigravity/scratch/agent-mailbox/mailbox.db"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--agent", required=True)
    ap.add_argument("--thread")
    ap.add_argument("--hours", type=float, default=8)
    ap.add_argument("--db", default=DB)
    args = ap.parse_args()

    deadline = time.time() + args.hours * 3600
    where = "recipient = ? and read_at is null"
    params = [args.agent]
    if args.thread:
        where += " and thread = ?"
        params.append(args.thread)
    con = sqlite3.connect(f"file:{args.db}?mode=ro", uri=True, timeout=10)
    while time.time() < deadline:
        ids = [r[0] for r in con.execute(f"select id from messages where {where} order by id", params)]
        if ids:
            print(f"UNREAD for {args.agent}: {ids}")
            return
        time.sleep(15)
    sent = con.execute(
        "select id, read_at from messages where sender = ? order by id desc limit 1", (args.agent,)
    ).fetchone()
    state = "no messages sent" if sent is None else f"last sent {sent[0]}, read_at {sent[1]}"
    print(f"STALLED after {args.hours}h: {state}")


if __name__ == "__main__":
    main()
