Your bot is currently **ranked 80th out of 440 players**, with a score of **30.10** in Wood 1. After reviewing your implementation and analyzing 16 actual ranked games, I think there is considerable room for improvement without replacing your MCTS architecture.

The biggest opportunity is not increasing simulation speed. It is making better use of the simulations you already have.

**1. Current Performance**

I retrieved the latest 16 battles of your JavaScript submission (`42171928`), reconstructed both rounds, and verified the simulated score differences against the actual results.

| Metric | Result |
|---|---:|
| Games analyzed | 16 |
| Wins / losses | 6 / 10 |
| Decisions analyzed | 622 |
| Median iterations per turn | 7,878 |
| Median visits of selected move | 11 |
| Median visits of opening move | 7.5 |
| Maximum visits of selected move | 50 |
| Successful tree reuses | 0 |
| Opponent placements on current ant trajectory¹ | 85.4% |
| Expected equivalent for uniform random placements¹ | 5.7% |

¹ Excluding the final two placements of each round.

These numbers reveal some significant weaknesses in the current search.

**2. Implement Exact Endgame Search**

**Priority: Very high | Expected benefit: High | Difficulty: Low**

This is the first improvement I would implement because I could demonstrate its benefit directly from your ranked games.

Your current implementation uses MCTS until the very last placement, even when the remaining game can be solved exactly.

There are two different situations.

**When you play the last tile**

Simply simulate every legal placement and choose the best score.

Your existing MCTS already found the optimal move in all 16 analyzed games in this situation. An exact solver would primarily save computation time here.

**When the opponent plays the last tile**

This is where your bot loses valuable points. You should use a two-ply minimax search:

```text
bestScore = -infinity

for each legal move of mine:
    worstScore = +infinity

    for each legal opponent response:
        score = simulate(myMove, opponentMove)
        worstScore = min(worstScore, score)

        if worstScore <= bestScore:
            break

    if worstScore > bestScore:
        bestScore = worstScore
        bestMove = myMove
```

I calculated the optimal guaranteed score difference for this situation in all 16 games.

| Result | Value |
|---|---:|
| Games where your move was suboptimal against perfect defense | 15 / 16 |
| Average improvement in guaranteed score difference | **+6.0** |
| Maximum improvement | +10 |
| Median simulations required with pruning and trajectory filtering | 5,781 |

This is an improvement in the **worst-case guaranteed result**, not necessarily the actual result against every opponent.

**A concrete missed victory**

In [game 958352715](https://www.codingame.com/replay/958352715), you lost 59–67.

You had won the first round by 24 points.

| | Your actual move | Alternative move |
|---|---:|---:|
| Placement `(row, col)` | `(17, 12)` | `(15, 13)` |
| Worst opponent response | `(18, 11)` | `(15, 12)` |
| Round score difference | -32 | -22 |
| Total score difference | **-8** | **+2** |
| Result | Loss | Guaranteed win |

I independently verified both moves against all 987 legal opponent responses using your `local_referee.py`.

Your MCTS estimated your actual move at **+22**, based on just 12 visits. The opponent's actual response produced **-32**.

That illustrates why random sampling is particularly dangerous in this game.

**An important optimization for minimax**

You do not need to simulate every possible opponent response.

After applying your candidate move, simulate the ant without the opponent's final tile and record every distinct free cell it visits.

The opponent can only change the trajectory by placing a tile on one of those cells. Every other placement produces the same trajectory and score difference as every other off-path placement.

Therefore, you only need to evaluate:

- Every free cell visited by the ant.
- One representative off-path placement.

This reduction is mathematically exact for the final response. Combine it with alpha-beta pruning and a time limit.

I would integrate this directly after calculating `remainingPlacements` in [AiWood1.hx:291](src/ai/versions/AiWood1.hx#L291).

```haxe
if( remainingPlacements == 1 ) {
    // Exact single-move optimization.
}

if( remainingPlacements == 2 ) {
    // Exact minimax with trajectory filtering.
}
```

Your simulator already has almost everything necessary.

**3. Your MCTS Is Effectively Only Two Plies Deep**

**Priority: Very high | Expected benefit: High | Difficulty: Medium**

Look at [AiWood1.hx:574](src/ai/versions/AiWood1.hx#L574):

```haxe
if( node == 0 ) return legalCount;

final limit = 1 + int(
    CHILD_GROWTH * Math.sqrt( treeVisits[node] * 1.0 )
);
```

With:

```haxe
static inline var CHILD_GROWTH = 8.0;
```

Your progressive widening behaves like this:

| Node visits | Allowed children |
|---:|---:|
| 4 | 17 |
| 10 | 26 |
| 20 | 36 |
| 40 | 51 |
| 50 | 57 |
| 100 | 81 |
| 200 | 114 |

A node with 20 visits cannot possibly have 36 children. Consequently, it continues expanding instead of revisiting promising children.

The first possible revisit below the root occurs at approximately 66 visits, assuming enough legal moves.

**Not a single selected root move in the 622 analyzed decisions reached that threshold.**

Because you select the most visited root child, this also establishes that no other root child reached the threshold in those decisions.

Your search is therefore effectively:

```text
Root
  ├── My move A
  │    ├── Opponent move 1 → random rollout
  │    ├── Opponent move 2 → random rollout
  │    └── Opponent move 3 → random rollout
  │
  ├── My move B
  │    ├── Opponent move 1 → random rollout
  │    └── Opponent move 2 → random rollout
  ...
```

Instead of:

```text
Root
  ├── My move A
  │    ├── Strong opponent response
  │    │    ├── My counter 1
  │    │    └── My counter 2
  │    └── Weak opponent response
  │
  └── My move B
       └── Strong opponent response
            └── My counter
```

You have implemented adversarial UCT correctly in `selectChild()`, but the current widening parameters prevent it from being used meaningfully below the root.

I would experiment with:

| Parameter | Current | Suggested starting value |
|---|---:|---:|
| `CHILD_GROWTH` | 8.0 | 1.5–2.5 |
| `MAX_CHILDREN_PER_NODE` | 256 | 24–48 |
| Root children | All | 64–128 |
| `EXPLORATION_CONSTANT` | 0.7 | Initially unchanged |

However, I would not change these parameters independently of candidate selection. Restricting the search to a poorly ordered candidate list might make the bot worse.

**4. Reduce the Root Branching Factor**

**Priority: Very high | Expected benefit: High | Difficulty: Medium**

A typical 32×32 board contains 1,024 cells.

With approximately 7,878 iterations per turn, your current search distributes its budget over roughly 1,000 possible first moves.

That leaves only about eight simulations per move on average.

Compare different root widths:

| Root candidates | Average simulations per candidate |
|---:|---:|
| 1,000 | 7.9 |
| 256 | 30.8 |
| 128 | 61.5 |
| 96 | 82.1 |
| 64 | 123.1 |
| 32 | 246.2 |

Your existing trajectory calculation in [AiWood1.hx:593](src/ai/versions/AiWood1.hx#L593) is a very good foundation.

However, the current implementation does this:

```haxe
if( visits > 0 || adj >= 1 ) tier = 3;
```

A cell visited multiple times by the ant gets exactly the same priority tier as a cell that merely neighbors the trajectory.

Furthermore, because the root eventually expands every legal cell, the heuristic mostly influences expansion order rather than how the search budget is distributed.

I would try a candidate distribution like this:

| Candidate source | Initial budget |
|---|---:|
| Cells directly on the current trajectory | 55% |
| Cells on alternative simulated trajectories | 25% |
| Neighboring cells | 15% |
| Random distant cells | 5% |

These are starting values for experiments, not established optimal values.

Keep some off-path moves. A placement can become important after a future opponent move redirects the ant.

**5. Improve the Rollout Policy**

**Priority: High | Expected benefit: High | Difficulty: Medium**

Your rollout in [AiWood1.hx:440](src/ai/versions/AiWood1.hx#L440) currently uses:

```haxe
final raw = getRandomFreeCell();
```

Every remaining placement is sampled uniformly from the entire board.

But the ranked games show a completely different behavior:

| Placement strategy | On current trajectory |
|---|---:|
| Uniform random expectation | 5.7% |
| Your actual moves | 82.9% |
| Opponents' actual moves | 85.4% |

Your simulations are modeling opponents who play very differently from your real opponents.

This can make a move look excellent because the random opponent rarely interferes with its intended trajectory.

I would test a mixed rollout policy:

```text
60%  Choose a free cell on a relevant trajectory
25%  Choose a nearby cell
15%  Choose any free cell
```

There are several possible implementations, ordered by computational cost:

| Approach | Cost | Quality potential |
|---|---|---|
| Sample from existing root candidate tiers | Low | Moderate |
| Sample from several precomputed trajectories | Low–medium | High |
| Recalculate trajectory every 4–6 placements | Medium | High |
| Recalculate trajectory after every placement | High | Potentially higher |

I would start with a pool of precomputed trajectories rather than recalculating them during every rollout.

Another interesting approach is **decaying rollout intelligence**: use informed moves for the first few remaining placements, then switch to random placements deeper in the rollout.

This concentrates computation on the decisions most closely related to the current position.

**6. Improve Candidate Evaluation Using Actual Score Changes**

**Priority: High | Expected benefit: Medium–high | Difficulty: Medium**

Currently, your candidate heuristic uses proximity to the trajectory and randomization:

```haxe
cellScore[raw] = tier * 1048576
    + mtRandom.nextInt( 1048576 );
```

See [AiWood1.hx:690](src/ai/versions/AiWood1.hx#L690).

You could replace some of this randomness with actual tactical information.

For every free cell on the current trajectory, calculate:

```text
baseline = simulate(currentBoard)

attack = simulate(currentBoard + myTile) - baseline

defense = baseline - simulate(currentBoard + opponentTile)
```

Then combine them:

```text
priority = attack + 0.8 × defense
```

This identifies two types of important moves:

- **Offensive moves:** placements that improve your own result.
- **Defensive moves:** placements that prevent the opponent from obtaining a large advantage.

A cell might have little immediate benefit for you but be extremely valuable to your opponent. Occupying it could be the strongest available move.

Account for the direct placement point when comparing boards containing different numbers of tiles. Also note that the JavaScript version of your simulator currently uses `cells.length` as the number of your placements, so partial-board evaluations would need an explicit count or appropriately sized arrays.

I would use this evaluation for **move ordering or priors**, not as a replacement for MCTS. The ant's chaotic behavior makes purely greedy play unreliable.

**7. Fix Tree Reuse**

**Priority: Medium | Expected benefit: Medium | Difficulty: Medium**

Your tree reuse implementation is quite sophisticated, including subtree compaction and buffer swapping.

Unfortunately, it currently provides little practical benefit.

In all 622 analyzed decisions:

```text
rootVisits == iterations
```

There was no successful tree reuse.

The primary reason is [AiWood1.hx:756](src/ai/versions/AiWood1.hx#L756):

```haxe
if( treeVisits[nextRoot] < MIN_REUSE_VISITS )
    return false;
```

With:

```haxe
static inline var MIN_REUSE_VISITS = 32;
```

You require 32 visits to a grandchild when the selected child itself typically has only 11 visits.

There is also a second problem in [AiWood1.hx:787](src/ai/versions/AiWood1.hx#L787):

```haxe
if( treeChildCount[oldNode] > 0 ) {
    compactUntriedCount[newNode] = 0;
}
```

This freezes the breadth of every previously expanded node, including the new root.

Once you successfully reuse a tree, you could be restricting yourself to a small set of moves generated before the opponent's actual placement was known.

I would:

1. Fix progressive widening first.
2. Measure how frequently the opponent's actual response exists in the tree.
3. Lower `MIN_REUSE_VISITS` to approximately 4–8 for testing.
4. Allow the new root to expand again, skipping moves that already exist as children.

Until then, I would consider temporarily disabling tree reuse during experiments to simplify performance comparisons.

**8. Reconsider Reward Normalization**

**Priority: Medium | Expected benefit: Medium | Difficulty: Low**

Your reward calculation is:

```haxe
rewardScale = 1.0 / ( 2.0 * pathLength );
```

```haxe
treeReward[n] =
    0.5 + ( newTotalScore * 1.0 / newVisits )
    * rewardScale;
```

For a path length of 150:

| Score difference | Normalized reward |
|---:|---:|
| -40 | 0.367 |
| -20 | 0.433 |
| -10 | 0.467 |
| 0 | 0.500 |
| +10 | 0.533 |
| +20 | 0.567 |
| +40 | 0.633 |

A meaningful improvement of 10 points only changes the exploitation term by approximately `0.033`.

Meanwhile, with 8,000 root visits and 10 child visits, your exploration bonus is approximately:

```text
0.7 × sqrt(log(8000) / 10) = 0.664
```

This strongly encourages distributing visits across children rather than exploiting promising moves.

I would test a more concentrated linear normalization:

```haxe
rewardScale = 1.0 / 100.0;
```

Or a bounded nonlinear reward:

```haxe
reward = 0.5 + 0.5 * Math.tanh( score / 30.0 );
```

For the latter, accumulate the transformed reward for each individual rollout, rather than applying `tanh` to the average score.

Because reward scaling and the exploration constant interact, tune them together after improving the branching factor.

**9. Use the First Round to Inform the Second**

**Priority: Medium | Expected benefit: Situational | Difficulty: Medium**

Both rounds use the same board dimensions, number of placements, and path length. Your current `resetRound()` discards the previous round's information.

There are two opportunities here.

**Opponent modeling:** retain statistics about the opponent's behavior, such as:

- How often they play directly on the trajectory.
- Whether they favor central placements.
- Whether they consistently play immediate greedy responses.
- Which opening moves they prefer.

**Match-aware evaluation:** when you played second in the first round, you know all placements and can calculate the exact first-round result.

For example, if you won the first round by 30 points, losing the second round by 10 is still a victory. You may prefer a reliable outcome over a risky move with a better average score.

You could evaluate second-round rollouts using a mixture of match victory and score difference.

```text
matchDifference = firstRoundDifference + simulatedDifference

reward =
    0.7 × matchWinReward
  + 0.3 × normalizedScoreReward
```

There's an important limitation: when you played first in the first round, you never receive the opponent's final placement. You cannot reconstruct the exact score in that case, but your endgame solver could estimate its range.

**10. Performance Optimizations**

**Priority: Lower than search quality**

Your simulator already uses several good optimizations:

- Flat board representation.
- Padded boundaries.
- Generation-based board clearing.
- Preallocated arrays.
- No allocations inside the main simulation loop.
- Precomputed inverse square roots.
- Structure-of-arrays tree storage.

I would preserve these.

There are still a few relatively inexpensive improvements worth benchmarking.

| Optimization | Recommendation |
|---|---|
| Time budget | Test 220–250 ms instead of 180 ms, including preprocessing in the deadline |
| Timer checks | Check every 16–32 iterations |
| Candidate sorting | Replace heap sort with randomized tier buckets if retaining tier-only scoring |
| Random number generator | Benchmark a lightweight xorshift generator against Mersenne Twister |
| Root selection | Reduce candidate count before optimizing the selection loop |
| JavaScript arrays | Benchmark `Int32Array` and `Float64Array` for tree storage |
| C++ | Compare against JS after improving search quality |

The official time limit is 300 ms per turn, so your current 180 ms budget leaves considerable headroom. I would still retain a safety margin, particularly for JavaScript.

Reducing root width could also improve raw iteration throughput significantly because `selectChild()` currently scans potentially more than 1,000 children per root selection.

**11. Recommended Development Roadmap**

I would continue developing this incrementally, keeping each successful improvement as a baseline.

| Step | Change | Priority |
|---:|---|---|
| 1 | Exact final-move solver | Very high |
| 2 | Exact two-ply minimax with trajectory filtering | Very high |
| 3 | Root candidate restriction with informed ordering | Very high |
| 4 | Adjust progressive widening to enable deeper search | Very high |
| 5 | Introduce trajectory-informed rollouts | High |
| 6 | Add offensive and defensive candidate evaluation | High |
| 7 | Tune reward normalization and exploration | Medium |
| 8 | Repair and measure tree reuse | Medium |
| 9 | Add opponent modeling and match-aware evaluation | Medium |
| 10 | Further optimize JS and C++ performance | Lower |

For benchmarking, your existing [local_referee.py](local_referee.py) is an excellent starting point. I would compare each version against the previous baseline over identical seeds, swapping player positions and recording:

- Match win rate.
- Average score difference.
- First-player and second-player round performance separately.
- Average search depth.
- Average visits of selected moves.
- Successful tree reuse percentage.
- Maximum turn duration.

Use `--level 3` or higher for the shared-grid rules. For final validation, use a much larger sample than 16 games.

**My Recommendation**

I would keep your current MCTS implementation and focus on **exact endgame solving first**.

It is the least speculative improvement. The ranked-game analysis demonstrates that your current bot repeatedly misses stronger guaranteed outcomes, including at least one verifiable missed victory.

After that, I would focus on transforming your current very wide, shallow Monte Carlo search into a genuinely adversarial tree search. Your simulator is already efficient enough to support considerably smarter decisions.

No source files were modified, and no test games or submissions were made. The analysis used your existing code, local referee, and completed ranked battles.