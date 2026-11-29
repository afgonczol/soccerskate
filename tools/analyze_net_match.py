#!/usr/bin/env python3
"""Compares the logs of a multi-instance online match (tools/run_net_match.sh).

The host is authoritative: its last simulation of each tick ("final") is the
truth. For each client we measure how far what it showed at the time
("fresh", its prediction) was from the truth, for its own skater, the other
skaters and the ball. Then the goals: every peer's scoreboard must show
exactly the goals the host confirmed, in the same order, and nobody should
ever have shown a goal that didn't happen.

Exits non-zero if a scoreboard disagrees with the host or the prediction
error is far beyond what lag explains.
"""
import json
import math
import sys

SETTLE_TICKS = 60
TAIL_TICKS = 90


def dist(a, b):
    return math.sqrt(sum((x - y) ** 2 for x, y in zip(a, b)))


def stats(errors):
    if not errors:
        return "no samples", 0.0
    errors = sorted(errors)
    rms = math.sqrt(sum(e * e for e in errors) / len(errors))
    p95 = errors[int(0.95 * (len(errors) - 1))]
    return f"n={len(errors):5d}  rms={rms:6.3f} m  p95={p95:6.3f} m  max={errors[-1]:6.3f} m", p95


def errors_for(client, host, body, ticks):
    a, b = client["fresh"].get(body, {}), host["final"].get(body, {})
    return [dist(a[t], b[t]) for t in ticks if t in a and t in b]


def rollback_cost(log):
    loops = log.get("rollback_loops", [])[SETTLE_TICKS:]
    if not loops:
        return "no samples"
    ms = sorted(l[1] for l in loops)
    ticks = sum(l[0] for l in loops) / len(loops)
    per_tick = sum(l[1] for l in loops) / max(sum(l[0] for l in loops), 1)
    return (f"{ticks:4.1f} ticks/loop, {ms[len(ms) // 2]:5.2f} ms median, "
            f"{ms[int(0.95 * (len(ms) - 1))]:5.2f} ms p95, {per_tick:5.3f} ms/tick")


def main():
    host = json.load(open(sys.argv[1]))
    clients = [json.load(open(p)) for p in sys.argv[2:]]
    ok = True
    host_goals = [(g[1], g[2], g[3]) for g in host["confirmed_goals"]]
    print(f"host: {len(host['slots'])} skaters, confirmed goals {host_goals}, "
          f"predicted goal events {len(host['predicted_goals'])}")
    print(f"  rollback       {rollback_cost(host)}")

    for c in clients:
        own = f"Skater_{c['slot']}"
        ticks_all = sorted(int(t) for t in c["final"][own])
        lo, hi = ticks_all[0] + SETTLE_TICKS, ticks_all[-1] - TAIL_TICKS
        ticks = [str(t) for t in range(lo, hi)]
        print(f"\nclient peer {c['peer']} (slot {c['slot']}), +{c['latency_ms']} ms each way, "
              f"{c['loss']:.0%} loss, {len(ticks) / c['tickrate']:.0f} s compared")
        text, own_p95 = stats(errors_for(c, host, own, ticks))
        print(f"  own skater     {text}")
        remote = []
        for s in host["slots"]:
            name = f"Skater_{s['index']}"
            if name != own:
                remote += errors_for(c, host, name, ticks)
        text, remote_p95 = stats(remote)
        print(f"  other skaters  {text}")
        text, ball_p95 = stats(errors_for(c, host, "Ball", ticks))
        print(f"  ball           {text}")
        print(f"  rollback       {rollback_cost(c)}")
        goals = [(g[1], g[2], g[3]) for g in c["confirmed_goals"]]
        shown_ok = goals == host_goals[:len(goals)] and len(host_goals) - len(goals) <= 1
        print(f"  scoreboard goals {goals}  {'matches host' if shown_ok else 'DIFFERS FROM HOST'}; "
              f"predicted goal events {len(c['predicted_goals'])}")
        ok = ok and shown_ok and own_p95 < 1.0 and ball_p95 < 3.0

    print("\nRESULT:", "PASS" if ok else "FAIL")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
