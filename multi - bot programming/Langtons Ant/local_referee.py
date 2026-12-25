#!/usr/bin/env python3
"""Local referee/runner for CodinGame's Langton's Ant.

Reproduces the game rules from the downloaded referee source
(incoming/LangtonsAnt/src/main/java/com/codingame/game/Referee.java),
runs two bot processes over stdin/stdout, and reports scores and timings.

Usage examples:
  python local_referee.py --level 2 --p0 "node dest/ai.js" --p1 boss2
  python local_referee.py --level 2 --dim 16 --rounds 18 --path 84 --p0 "node dest/ai.js" --p1 "node other.js"
  python local_referee.py --level 2 --games 20 --p0 "node dest/ai.js" --p1 boss2
"""
import argparse
import os
import queue
import random
import shlex
import subprocess
import sys
import threading
import time

DIR_ROW = [0, -1, 0, 1]
DIR_COL = [1, 0, -1, 0]

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", "incoming", "LangtonsAnt", "config"))
BOSS_ALIASES = {
    "boss1": os.path.join(SOURCE_ROOT, "level1", "Boss.java"),
    "boss2": os.path.join(SOURCE_ROOT, "level2", "Boss.java"),
    "boss3": os.path.join(SOURCE_ROOT, "level3", "Boss.java"),
    "boss4": os.path.join(SOURCE_ROOT, "level4", "Boss.java"),
    "bosstemp": os.path.join(SOURCE_ROOT, "level_temp", "Boss.java"),
}


class JavaRandom:
    """java.util.Random, enough for nextInt(bound)."""

    def __init__(self, seed):
        self.seed = (seed ^ 0x5DEECE66D) & ((1 << 48) - 1)

    def next(self, bits):
        self.seed = (self.seed * 0x5DEECE66D + 0xB) & ((1 << 48) - 1)
        return self.seed >> (48 - bits)

    def next_int(self, bound):
        if bound <= 0:
            raise ValueError("bound must be positive")
        if (bound & -bound) == bound:
            return (bound * self.next(31)) >> 31
        while True:
            bits = self.next(31)
            val = bits % bound
            # Java computes bits - val + (bound - 1) in 32-bit signed ints.
            if ((bits - val + (bound - 1)) & 0xFFFFFFFF) < 0x80000000:
                return val


def game_params(level, seed=None, dim=None, rounds=None, path=None):
    """Return (dim, rounds, path_length_input, total_ant_steps, grids).

    Mirrors Referee.init(). In level 1 and 2 each player has their own grid;
    total_ant_steps is split between the two ants, and the pathLength sent to
    the bots is total_ant_steps // 2. In level >= 3 there is one shared grid and
    the ant takes pathLength (= total_ant_steps) steps.
    """
    rng = JavaRandom(seed) if seed is not None else None

    def rnd(bound):
        if rng is not None:
            return rng.next_int(bound)
        return random.randrange(bound)

    if level == 1:
        grids, d, r, total = 2, 15, 20, 150
    elif level == 2:
        grids = 2
        d = 10 + rnd(10)
        r = 15 + rnd(25)
        total = 100 + 2 * rnd(50)
    else:
        grids = 1
        d = 25 + rnd(11)
        r = 15 + rnd(10)
        total = 100 + 2 * rnd(50)

    if dim is not None:
        d = dim
    if rounds is not None:
        r = rounds
    if path is not None:
        if grids == 2:
            total = path * 2
        else:
            total = path
    sent_path = total // grids if grids == 2 else total
    return d, r, sent_path, total, grids


class Agent:
    def __init__(self, index, spec, timeout_s, cwd):
        self.index = index
        self.spec = spec
        self.timeout_s = timeout_s
        if spec in BOSS_ALIASES:
            cmd = ["java", BOSS_ALIASES[spec]]
        else:
            cmd = shlex.split(spec, posix=False)
            # Strip quotes shlex kept in non-posix mode.
            cmd = [c.strip('"') if len(c) >= 2 and c[0] == c[-1] == '"' else c for c in cmd]
            exe = os.path.basename(cmd[0]).lower()
            shim = os.path.join(HERE, "cg_node.js")
            if exe in ("node", "node.exe") and len(cmd) >= 2 and os.path.normcase(cmd[1]) != os.path.normcase(shim):
                cmd = [cmd[0], shim] + cmd[1:]
        self.cmd = cmd
        self.proc = subprocess.Popen(
            cmd,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            cwd=cwd,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
        )
        self.outq = queue.Queue()
        self.errq = queue.Queue()
        self.max_turn_ms = 0.0
        self.total_turn_ms = 0.0
        self.turns = 0
        threading.Thread(target=self._pump, args=(self.proc.stdout, self.outq), daemon=True).start()
        threading.Thread(target=self._pump, args=(self.proc.stderr, self.errq), daemon=True).start()

    def _pump(self, stream, q):
        try:
            for line in stream:
                q.put(line.rstrip("\r\n"))
        except Exception:
            pass
        q.put(None)

    def send(self, line):
        try:
            self.proc.stdin.write(line + "\n")
            self.proc.stdin.flush()
        except Exception as e:
            raise RuntimeError(f"write failed: {e}")

    def readline(self, timeout_s=None):
        timeout = timeout_s if timeout_s is not None else self.timeout_s
        try:
            line = self.outq.get(timeout=timeout)
        except queue.Empty:
            raise TimeoutError(f"timeout after {timeout*1000:.0f} ms")
        if line is None:
            raise EOFError("process closed stdout")
        return line

    def ask(self, line):
        t0 = time.perf_counter()
        self.send(line)
        out = self.readline()
        ms = (time.perf_counter() - t0) * 1000.0
        self.turns += 1
        self.total_turn_ms += ms
        self.max_turn_ms = max(self.max_turn_ms, ms)
        return out, ms

    def stderr_tail(self, limit=20):
        lines = []
        while True:
            try:
                item = self.errq.get_nowait()
            except queue.Empty:
                break
            if item is None:
                continue
            lines.append(item)
        return lines[-limit:]

    def close(self):
        try:
            self.proc.stdin.close()
        except Exception:
            pass
        try:
            self.proc.terminate()
        except Exception:
            pass
        try:
            self.proc.wait(timeout=1)
        except Exception:
            try:
                self.proc.kill()
            except Exception:
                pass


def parse_action(line):
    parts = line.strip().split()
    if len(parts) != 2:
        raise ValueError(f"expected two integers, got {line!r}")
    return int(parts[0]), int(parts[1])


def run_ant(grid, n, row, col, direction, color, steps, scores, log=None, tag=""):
    """Advance one ant in place. Returns True if it left the grid."""
    for step in range(steps):
        cell = grid[row][col]
        if cell == 0:
            direction = (direction + 3) % 4
            grid[row][col] = color + 1
            scores[color] += 1
            if log is not None:
                log(f"  {tag} step {step}: ({row},{col}) white -> paint P{color}, turn right, dir={direction}")
        else:
            direction = (direction + 1) % 4
            owner = cell - 1
            scores[owner] -= 1
            color = owner
            grid[row][col] = 0
            if log is not None:
                log(f"  {tag} step {step}: ({row},{col}) P{owner} tile -> clear, turn left, ant=P{color}, dir={direction}")
        row += DIR_ROW[direction]
        col += DIR_COL[direction]
        if not (0 <= row < n and 0 <= col < n):
            if log is not None:
                log(f"  {tag} ant left the grid after step {step} at ({row},{col})")
            return True
    return False


def main():
    ap = argparse.ArgumentParser(description="Local Langton's Ant referee")
    ap.add_argument("--level", type=int, default=2, help="league level: 1, 2 (own grids) or 3+ (shared grid)")
    ap.add_argument("--seed", type=int, default=None, help="Java Random seed (reproduces game params)")
    ap.add_argument("--dim", type=int, default=None)
    ap.add_argument("--rounds", type=int, default=None)
    ap.add_argument("--path", type=int, default=None, help="pathLength as sent to the bots")
    ap.add_argument("--p0", default="node dest/ai.js", help="command for player 0 (or boss1..boss4)")
    ap.add_argument("--p1", default="boss2", help="command for player 1 (or boss1..boss4)")
    ap.add_argument("--timeout", type=float, default=1.0, help="per-turn timeout in seconds (default 1.0)")
    ap.add_argument("--games", type=int, default=1)
    ap.add_argument("--log", action="store_true")
    ap.add_argument("--verbose", action="store_true", help="log every ant step")
    ap.add_argument("--cwd", default=HERE)
    args = ap.parse_args()
    if args.verbose:
        args.log = True

    log = (lambda s: print(s)) if args.log else (lambda s: None)

    wins = [0, 0, 0]  # p0, p1, draw
    scores_sum = [0, 0]
    errors = 0
    successes = 0
    seeds = []
    if args.seed is not None:
        seeds = [args.seed + i for i in range(args.games)]
    elif args.games > 1:
        seeds = [random.randrange(1 << 63) - (1 << 62) for _ in range(args.games)]
    else:
        seeds = [None]

    for gi, seed in enumerate(seeds):
        if args.log and args.games > 1:
            print(f"===== game {gi + 1}/{args.games} seed={seed} =====")
        # Wrap agent timeouts as losses by monkey-patching per-game is messy;
        # instead run with a try in a helper.
        try:
            res = play_game_with_errors(args.level, seed, args.dim, args.rounds, args.path,
                                        args.p0, args.p1, args.timeout, args.cwd, log, args.verbose)
        except Exception as e:
            print(f"game error: {e}", file=sys.stderr)
            errors += 1
            continue
        successes += 1
        scores_sum[0] += res["scores"][0]
        scores_sum[1] += res["scores"][1]
        w = res["winner"]
        wins[0 if w == 0 else 1 if w == 1 else 2] += 1
        wname = "P0" if w == 0 else "P1" if w == 1 else "draw"
        line = (f"level={res['level']} seed={res['seed']} dim={res['dim']} rounds={res['rounds']} "
                f"path={res['path']} | scores P0={res['scores'][0]} P1={res['scores'][1]} winner={wname}")
        line += (f" | max_ms P0={res['max_ms'][0]:.0f} P1={res['max_ms'][1]:.0f}"
                 f" avg_ms P0={res['avg_ms'][0]:.1f} P1={res['avg_ms'][1]:.1f}")
        if res.get("error"):
            line += f" | {res['error']}"
        print(line)

    if args.games > 1 and successes:
        print(f"summary: games={successes} P0 wins={wins[0]} P1 wins={wins[1]} draws={wins[2]} "
              f"avg scores P0={scores_sum[0]/successes:.1f} P1={scores_sum[1]/successes:.1f}")


def play_game_with_errors(level, seed, dim, rounds, path, p0_spec, p1_spec, timeout_s, cwd, log_fn, verbose):
    """Run one game; a timeout/EOF/invalid action from a bot becomes that bot's loss."""
    d, r, sent_path, total_ant_steps, grids_count = game_params(level, seed, dim, rounds, path)
    specs = [p0_spec, p1_spec]
    agents = [Agent(i, specs[i], timeout_s, cwd) for i in range(2)]
    result = {
        "level": level, "seed": seed, "dim": d, "rounds": r, "path": sent_path,
        "grids": grids_count, "scores": [None, None], "winner": None, "error": None,
        "max_ms": [0.0, 0.0], "avg_ms": [0.0, 0.0],
    }

    def fail(pidx, reason):
        result["error"] = f"P{pidx}: {reason}"
        result["scores"][pidx] = -1
        result["scores"][1 - pidx] = 1
        result["winner"] = 1 - pidx

    def ask(p, inp, turn_label):
        try:
            out, ms = agents[p].ask(inp)
        except TimeoutError as e:
            fail(p, f"{e} at {turn_label}")
            return None
        except EOFError as e:
            tail = "\n".join(agents[p].stderr_tail())
            fail(p, f"{e} at {turn_label}" + (f"\n  stderr: {tail}" if tail else ""))
            return None
        return out, ms

    try:
        for a in agents:
            a.send(str(d))
            a.send(str(r))
            a.send(str(sent_path))

        if grids_count == 2:
            grids = [[[0] * d for _ in range(d)] for _ in range(2)]
            scores = [0, 0]
            last_action = None
            for turn in range(2 * r):
                p = turn % 2
                inp = "-1 -1" if last_action is None else f"{last_action[0]} {last_action[1]}"
                res = ask(p, inp, f"move {turn + 1}")
                if res is None:
                    return result
                out, ms = res
                try:
                    row, col = parse_action(out)
                except Exception as e:
                    fail(p, f"bad output at move {turn + 1}: {out!r} ({e})")
                    return result
                if not (0 <= row < d and 0 <= col < d):
                    fail(p, f"out of bounds ({row},{col}) at move {turn + 1}")
                    return result
                if grids[p][row][col] != 0:
                    fail(p, f"tile ({row},{col}) already colored at move {turn + 1}")
                    return result
                grids[p][row][col] = p + 1
                scores[p] += 1
                last_action = (row, col)
                log_fn(f"frame {turn + 1} P{p} ({inp}) -> {row} {col} [{ms:.1f}ms]")

            for g in range(2):
                log_fn(f"--- ant moves on grid P{g} for {sent_path} steps ---")
                run_ant(grids[g], d, d // 2, d // 2, 1, g, sent_path, scores,
                        log_fn if verbose else None, f"P{g}")
            result["scores"] = scores
        else:
            total_scores = [0, 0]
            for rnd in range(2):
                if rnd == 1:
                    try:
                        agents[0].send("-2 -2")
                        agents[0].readline()
                        log_fn("frame -- P0 (-2 -2) -> ignored")
                    except Exception as e:
                        log_fn(f"frame -- P0 (-2 -2) failed ({e}), ignored")
                grid = [[0] * d for _ in range(d)]
                round_scores = [0, 0]
                last_action = None
                first = rnd
                for k in range(2 * r):
                    p = (first + k) % 2
                    inp = "-1 -1" if last_action is None else f"{last_action[0]} {last_action[1]}"
                    res = ask(p, inp, f"round {rnd + 1} move {k + 1}")
                    if res is None:
                        return result
                    out, ms = res
                    try:
                        row, col = parse_action(out)
                    except Exception as e:
                        fail(p, f"bad output round {rnd + 1} move {k + 1}: {out!r} ({e})")
                        return result
                    if not (0 <= row < d and 0 <= col < d):
                        fail(p, f"out of bounds ({row},{col}) round {rnd + 1}")
                        return result
                    if grid[row][col] != 0:
                        fail(p, f"tile ({row},{col}) already colored round {rnd + 1}")
                        return result
                    grid[row][col] = p + 1
                    round_scores[p] += 1
                    last_action = (row, col)
                    log_fn(f"round {rnd + 1} move {k + 1} P{p} ({inp}) -> {row} {col} [{ms:.1f}ms]")
                ant_color = 0 if rnd == 0 else 1
                log_fn(f"--- round {rnd + 1}: ant moves for {sent_path} steps, starting color P{ant_color} ---")
                run_ant(grid, d, d // 2, d // 2, 1, ant_color, sent_path, round_scores,
                        log_fn if verbose else None, f"R{rnd + 1}")
                log_fn(f"round {rnd + 1} scores: P0={round_scores[0]} P1={round_scores[1]}")
                total_scores[0] += round_scores[0]
                total_scores[1] += round_scores[1]
            result["scores"] = total_scores

        if result["winner"] is None:
            s0, s1 = result["scores"]
            result["winner"] = 0 if s0 > s1 else 1 if s1 > s0 else -1
        return result
    finally:
        for i, a in enumerate(agents):
            result["max_ms"][i] = a.max_turn_ms
            result["avg_ms"][i] = (a.total_turn_ms / a.turns) if a.turns else 0.0
        for a in agents:
            a.close()


if __name__ == "__main__":
    main()
