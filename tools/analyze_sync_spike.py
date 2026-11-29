#!/usr/bin/env python3
"""Compares host and client logs from the netcode sync spike.

The host is authoritative, so its last simulation of each tick ("final") is
the truth. We measure:

  * own skater, client final vs host final: must match exactly. The client
    re-simulates its own skater with the same inputs the host used, so any
    difference means the simulation isn't deterministic across peers.
  * own skater, client fresh vs host final: what the client player sees of
    themselves. Should be ~0, since nothing else affects them yet.
  * remote skater, client fresh vs host final: what the client sees of the
    host's skater, predicted by repeating its last known input.
  * client skater, host fresh vs host final: the host's own guess about the
    client's skater before that client's input arrived.

Exit status is non-zero if the own-skater checks fail.
"""
import json
import math
import sys

SETTLE_TICKS = 60   # skip the first second after the client joins
TAIL_TICKS = 60     # skip the last second (may be unconfirmed)


def dist(a, b):
    return math.sqrt(sum((x - y) ** 2 for x, y in zip(a, b)))


def stats(errors):
    if not errors:
        return "no samples"
    errors = sorted(errors)
    rms = math.sqrt(sum(e * e for e in errors) / len(errors))
    p95 = errors[int(0.95 * (len(errors) - 1))]
    return f"n={len(errors):5d}  rms={rms:7.4f} m  p95={p95:7.4f} m  max={errors[-1]:7.4f} m"


def compare(a, b, ticks):
    return [dist(a[t], b[t]) for t in ticks if t in a and t in b]


def main():
    host = json.load(open(sys.argv[1]))
    client = json.load(open(sys.argv[2]))
    own = f"Skater_{client['peer']}"
    remote = "Skater_1"

    client_ticks = sorted(int(t) for t in client["final"][own])
    lo, hi = client_ticks[0] + SETTLE_TICKS, client_ticks[-1] - TAIL_TICKS
    ticks = [str(t) for t in range(lo, hi)]

    print(f"latency {host['latency_ms']} ms one way (~{2 * host['latency_ms']} ms RTT), "
          f"loss {host['loss']:.0%}, {len(ticks)} ticks compared ({len(ticks) / host['tickrate']:.1f} s)")
    print(f"re-simulated ticks  host: {host['resims']}  client: {client['resims']}")

    own_final = compare(client["final"][own], host["final"][own], ticks)
    own_fresh = compare(client["fresh"][own], host["final"][own], ticks)
    remote_fresh = compare(client["fresh"][remote], host["final"][remote], ticks)
    host_guess = compare(host["fresh"][own], host["final"][own], ticks)

    print("own skater    client final vs host:", stats(own_final))
    print("own skater    client fresh vs host:", stats(own_fresh))
    print("remote skater client fresh vs host:", stats(remote_fresh))
    print("client skater host fresh vs final: ", stats(host_guess))

    ok = bool(own_final) and max(own_final) < 0.001 and max(own_fresh) < 0.05
    print("RESULT:", "PASS" if ok else "FAIL")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
