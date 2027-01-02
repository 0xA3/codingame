I reviewed the whole bot path (`Ai2`, `MainAi`, MCTS, board code) rather than only `Ai2.hx`. It is not correct yet: I compiled `MainAi` to JS and ran it through a local CodinGame-rule harness. As seat 0 it went **0 wins / 9 losses / 1 crash** in 10 seeds against a simple “win/block else random” opponent; as seat 1 it crashed on the first opponent move in **10/10** games.

### Blocking bugs

1. **MCTS parent links are never assigned, so backpropagation is broken.**
   - `expandNode` calls `nodePool.get(state)` without passing the parent (`MonteCarloTreeSearch.hx:172`).
   - Every tree node ends up with `parent == Node.NO_NODE` (`NodePool.hx:19-29`).
   - `backPropagation` (`MonteCarloTreeSearch.hx:210-216`) therefore only updates the leaf’s visit count/score; root children stay at 0 visits, UCT is meaningless, and the search is effectively not working.
   - Fix: `nodePool.get(state, node)` and verify recycling keeps parent links valid.

2. **The bot crashes whenever it moves second.**
   - `opponent` is not initialized in the MCTS constructor (`MonteCarloTreeSearch.hx:23`), but `Ai2.setInputs()` calls `getNodeOfMove()` before the first `findNextMove()`.
   - `getNodeOfMove` then uses `opponent == 0` (`MonteCarloTreeSearch.hx:53-55`), hitting `Error: illegal player undefined/0`.
   - Fix: initialize `opponent` in the constructor (e.g. after the root toggle, `opponent = rootNode.state.player` or pass the player explicitly). CodinGame can start you as either player; `-1 -1` only means you start.

3. **`nextIndex` is not copied when copying boards.**
   - `UltimateBitBoard.copy()` and `getContentFrom()` (`UltimateBitBoard.hx:44-60`) copy the small boards and masks but not `nextIndex`.
   - `simulateRandomPlayout` creates a temporary state from the node’s board; the first `randomPlay()` calls `getEmptyPositions()` using a stale or `-1` `nextIndex`, so the first rollout move is made in the wrong small board (or anywhere) instead of the forced board.
   - Fix: copy `nextIndex` in both `copy()` and `getContentFrom()`.

4. **Draw small boards break master win detection, and majority scoring is missing.**
   - For a drawn small board, `performMove` sets both P1 and P2 bits on the over-board (`UltimateBitBoard.hx:87-90`).
   - `BitBoard.getValue()` checks `board1` first (`BitBoard.hx:111`), so a drawn small board is treated as a **P1 win** during row/column/diagonal checks. A line containing a draw and two P1 boards can falsely declare a P1 master win.
   - Also, CodinGame’s rule says that if nobody aligns 3 small boards, the player with the most small-board wins wins. The current code always returns `DRAW` when all 9 finish without a master line.
   - This is also the likely cause of the observed `Error: Node has not children` crash: the bot’s internal board thinks the game is terminal while the real game is still running.
   - Fix: represent drawn boards separately or as neutral (do not set either P1/P2 bit); make win checks ignore draws; at exhaustion compute majority from P1/P2 small-board counts.

5. **Bad terminal-score hack and UCT edge case.**
   - `simulateRandomPlayout` contains `node.parent.state.winScore = Integer.MIN_VALUE` (`MonteCarloTreeSearch.hx:184-186`). With parent links fixed, this poisons the parent’s score; remove this block and let normal backpropagation handle losses.
   - `uctValue` computes `Math.log(totalVisit)` when `totalVisit == 0` (`MonteCarloTreeSearch.hx:149-163`), yielding `NaN`; guard it.
   - `WIN_SCORE = 10` with exploration coefficient `1.41` scales the exploitation term by 10× relative to standard UCB1. Normalize scores to `0..1` or scale the exploration constant accordingly.

6. **Tree recycling mutates arrays while iterating and leaks siblings.**
   - `findNextMove` iterates `for( child in rootNode.children )` while `recycleBranch` removes entries from the same array (`MonteCarloTreeSearch.hx:113`, `NodePool.hx:77`). This can skip siblings and leave orphaned nodes/states. Iterate over a copy or use a reverse/while loop.
   - `getNodeOfMove` only recycles the old root when moving to a found child (`MonteCarloTreeSearch.hx:46`); the other child subtrees are orphaned instead of recycled.
   - Guard `if( node.parent != Node.NO_NODE )` in `NodePool.recycle`/`recycleBranch`.

### Ai2 / gameplay suggestions

- `Ai2.squareIndex` is always `0` (`Ai2.hx:17`), so `Transform.getGlobalY/X(0, move.y)` is just identity. The MCTS move is already a global `ultimatePositions[y][x]` position; simplify `process()` to output `'${move.y} ${move.x}'` and remove the unused `squareIndex`/transform logic.
- `validPositions` is stored in `Ai2` but never used. Use it to filter the root moves and as a fallback if MCTS ever finds no child or throws; currently that produces an instant loss.
- Remove debug/perf overhead from the submission:
  - `UltimateBitBoard.performMove` builds `beforeMove` strings and compares `smallBoardsToString()`/`overBoardToString()` on every simulated move (`UltimateBitBoard.hx:75,112`). Guard behind `#if debug` or remove.
  - Remove per-turn `printErr` stats in `findNextMove` and the first-move message in `Ai2`.
- **Timing:** normal turns have a 100 ms limit and the first two turns 1000 ms. `responseTime = 0.09` leaves only 10 ms of margin, and the search checks the deadline only at the top of the loop; there is no timeout check inside expansion/playouts. Use ~70–80 ms for normal turns, ~900 ms for the first turns, check the clock inside the search, and always guarantee a legal fallback move.
- The current test suite does not compile (`State.create`, `Node.create`, `fromState` are missing; `Node.children` is `final`). Update it and add regression tests for: bot moving second, `nextIndex` copying, draw/master detection, majority end, and backprop updating ancestors.
- `dest/ai.js` is older than the latest edits to `MonteCarloTreeSearch.hx` and `NodePool.hx`; rebuild it before submitting. The `littleBigInt` library is not used and can likely be dropped.

### Strength improvements after correctness

- Fix the tree first; with parent links and proper backpropagation it should immediately be much stronger.
- Expand lazily (one child per iteration or generate children on demand) instead of copying up to 81 boards at once.
- Replace `children.sort()` selection with a single-pass max scan and random tie-breaking.
- Improve rollouts with simple tactics: take immediate small-board wins, block opponent small-board wins, prefer centers/corners, and avoid sending the opponent to a board where they can win.
- At the root, check for an immediate master-board win or mandatory block before spending the full search budget.
- Consider scoring terminal majority outcomes by the small-board difference rather than treating them as draws.