#!/usr/bin/env python3
"""Run local matches with the TryAngle-Catch referee jar (parallel over seeds).

Usage:
  python run_matches.py --bot0 "node ..\cgarena\shim.js ../dest/ai.js" --bot1 "python boss_level1.py" --seeds 1-20
  python run_matches.py ... --seeds 1-40 --jobs 8 --league 1 --verbose

Prints a table of scores and a summary (bot0 wins / losses / draws).
"""
import argparse
import json
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
REFEREE = HERE / "referee.jar"


def run_match(seed, league, bot0, bot1, verbose=False):
    cmd = ["java", "--add-opens", "java.base/java.lang=ALL-UNNAMED", "-jar", str(REFEREE),
           str(seed), str(league), bot0, bot1]
    if verbose:
        cmd.append("--verbose")
    proc = subprocess.run(cmd, capture_output=True, text=True)
    scores = None
    fail = None
    lines = []
    for line in proc.stdout.splitlines():
        if line.startswith("RESULT "):
            data = json.loads(line[len("RESULT "):])
            scores = {int(k): v for k, v in data["scores"].items()}
            fail = data.get("fail")
        elif verbose:
            lines.append(line)
    return seed, scores, fail, lines


def parse_seeds(text):
    seeds = []
    for part in text.split(","):
        if "-" in part:
            a, b = part.split("-")
            seeds.extend(range(int(a), int(b) + 1))
        else:
            seeds.append(int(part))
    return seeds


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--bot0", required=True)
    parser.add_argument("--bot1", required=True)
    parser.add_argument("--seeds", default="1-20")
    parser.add_argument("--league", type=int, default=1)
    parser.add_argument("--jobs", type=int, default=8)
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args()

    seeds = parse_seeds(args.seeds)
    wins = losses = draws = failures = 0
    total0 = total1 = 0

    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        results = list(pool.map(lambda s: run_match(s, args.league, args.bot0, args.bot1, args.verbose), seeds))

    for seed, scores, fail, lines in results:
        if scores is None:
            failures += 1
            print("seed %-6s FAILED %s" % (seed, fail))
            continue
        s0, s1 = scores.get(0, -999), scores.get(1, -999)
        total0 += s0
        total1 += s1
        if s0 > s1:
            wins += 1
            mark = "WIN "
        elif s0 < s1:
            losses += 1
            mark = "LOSS"
        else:
            draws += 1
            mark = "DRAW"
        print("seed %-6s %s %4d : %-4d" % (seed, mark, s0, s1))
        for line in lines:
            print("   " + line)

    n = len(seeds)
    print("\n%d games: %d wins, %d losses, %d draws, %d failures" % (n, wins, losses, draws, failures))
    print("avg score: %.1f : %.1f" % (total0 / max(1, n), total1 / max(1, n)))
    return 0 if losses == 0 and failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
