I reviewed your Haxe implementation, the beam search, the game-state simulation, the evaluation function and the unit tests against the [official Fall Challenge 2020 rules](https://www.codingame.com/multiplayer/bot-programming/fall-challenge-2020).

**I would keep the beam search.** It's a good algorithm for this game. The biggest opportunities for improvement are the accuracy of the simulation, the evaluation function and the efficient use of the available computation time.

There are also several concrete bugs that are probably costing you games.

## 1. Critical Bugs

### REST is never available in the actual game

**Priority: Critical**

[Main.hx:32-45](src/Main.hx#L32) and [State.hx:143-152](src/game/data/State.hx#L143)

You add a `REST` action when simulating a cast:

```haxe
if( !hasRestAction ) childActions.push( restAction );
```

However, every real turn starts with a completely new state constructed from CodinGame's input. That input never contains a `REST` action.

Consequently, your beam search can plan something like:

```text
CAST 78 → REST → CAST 78 → BREW 51
```

But when the next real turn arrives, it cannot actually choose `REST`.

I verified this with your existing JavaScript build using a synthetic position with exhausted spells, no available learn actions and no brewable potions. The bot returned `WAIT` instead of `REST`.

**Why your local simulator doesn't catch this:** [MainLocal.hx:66](src/MainLocal.hx#L66) retains the previous simulated state's actions through `createRootState()`, including the generated `REST` action.

**Solution:** Generate `REST` in `getChildStates()` whenever at least one of your own spells is exhausted, independently of the previous action.

This is the first thing I would fix.

### REST incorrectly increases the spell count

**Priority: High**

[State.hx:213-218](src/game/data/State.hx#L213)

```haxe
p1Spells + 1,
```

Resting doesn't teach you a spell. Because your evaluation rewards each spell with `0.4` points, the search receives an artificial reward for resting.

This also makes unnecessary cast/rest cycles more attractive.

### LEARN ignores the ingredient reward

**Priority: High**

[State.hx:171-201](src/game/data/State.hx#L171)

Currently:

```haxe
final inv0 = p1Inv0 - inputAction.tomeIndex;
```

You subtract the cost of learning but ignore `taxCount`.

The correct inventory calculation would be:

```haxe
final inv0 = Std.int( Math.min(
    10 - p1Inv1 - p1Inv2 - p1Inv3,
    p1Inv0 - inputAction.tomeIndex + inputAction.taxCount
));
```

You also need to increment the tax count of the spells preceding the learned spell in the tome, while reducing the indices of subsequent spells.

This is particularly important because learning a spell can be an excellent way to acquire ingredients without casting or resting.

### Learned spells retain their learning cost

**Priority: High**

[Action.hx:64-71](src/game/data/Action.hx#L64) and [Action.hx:109-111](src/game/data/Action.hx#L109)

When converting a learned spell into a castable spell, you preserve its `tomeIndex`.

Your castability check then contains:

```haxe
&& inv0 - tomeIndex * times >= 0
```

This incorrectly requires the player to have enough tier-0 ingredients to pay the learning cost again, even though casting doesn't require that payment.

Consider your existing test position `INPUT_ACTIONS_90`:

```text
12 LEARN 2 1 0 0 0 3 0 0 0
```

You start with three tier-0 ingredients.

| Action | Correct inventory | Your simulation |
|---|---|---|
| Start | `[3,0,0,0]` | `[3,0,0,0]` |
| LEARN 12 | `[0,0,0,0]` | `[0,0,0,0]` |
| Cast learned spell | `[2,1,0,0]` | Not allowed |

This makes some of the most valuable early-game spells appear much less attractive than they really are.

Remove the `tomeIndex` condition completely from `checkCastable()` and reset the tome-specific fields when converting a spell.

## 2. Evaluation Function

**Priority: Very high**

[State.hx:225-232](src/game/data/State.hx#L225)

Your current evaluation is essentially:

```haxe
final stateScore =
    p1Score
    + p1Inv0
    + p1Inv1 * 2
    + p1Inv2 * 3
    + p1Inv3 * 4
    + p1Potions * 1.1
    + p1Spells * 0.4;

return stateScore * Math.pow( 0.95, depth );
```

There are three fundamental problems with this evaluation.

### The depth discount has no effect

Your beam search compares states at the same depth. Therefore, every candidate being compared is multiplied by exactly the same factor.

For example:

| State | Raw score | Depth 5 | Depth 10 |
|---|---:|---:|---:|
| A | 20 | 15.48 | 11.97 |
| B | 18 | 13.93 | 10.78 |
| C | 15 | 11.61 | 8.98 |

The order never changes.

Your `parentScore` argument is also unused.

Instead, I would discount the **reward of an action when it happens**, particularly brewing:

```haxe
discountedRevenue += price * Math.pow( 0.95, depth );
```

This makes brewing a potion on turn three more valuable than brewing the same potion on turn eight.

You could precompute the discount factors to avoid calling `Math.pow()` for every generated state.

### Ingredients are too valuable relative to actual points

Your evaluation assigns four points to each tier-3 ingredient. However, at the end of the game, each remaining ingredient above tier 0 is worth exactly **one point**.

This can produce very bad decisions.

I tested a synthetic final-turn position using one of the actual recipes from your `INPUT_ACTIONS_80` fixture:

```text
Inventory: [0,0,0,4]

BREW 61: consume four tier-3 ingredients for 16 points
CAST 78: produce two tier-0 ingredients
```

| Action | Your evaluation before discount | Actual final points |
|---|---:|---:|
| BREW 61 | 17.1 | **16** |
| CAST 78 | **18.0** | 4 |

Your JavaScript bot actually selected `CAST 78` in this test.

That's a loss of 12 points on a single move.

### Ingredients are valued independently of recipes

An inventory of `[0,0,0,4]` might be extremely valuable if there is a recipe requiring four tier-3 ingredients.

It might also be nearly useless if every available recipe requires tier-1 and tier-2 ingredients.

I would replace part of the generic ingredient valuation with **recipe-specific progress**.

For each available potion, estimate the missing ingredients:

```haxe
final missing0 = Math.max( 0, -recipe.delta0 - inv0 );
final missing1 = Math.max( 0, -recipe.delta1 - inv1 );
final missing2 = Math.max( 0, -recipe.delta2 - inv2 );
final missing3 = Math.max( 0, -recipe.delta3 - inv3 );
```

A simple initial heuristic could be:

```haxe
final distance =
    missing0
    + missing1 * 2
    + missing2 * 3
    + missing3 * 4;

final potential = recipe.price / ( 1 + distance );
```

Then reward the best and second-best potion opportunities.

Eventually, I would replace this estimated distance with the actual minimum number of turns required to brew a potion, taking the available spells into account.

## 3. Endgame Strategy

**Priority: Very high**

[Main.hx:16](src/Main.hx#L16) defines:

```haxe
public static inline var END_POTIONS = 6;
```

However, it is never used.

Furthermore, the potion counts of both players are initialized to zero on every real turn.

```haxe
parseInt( inputsP1[4] ), 0, 0,
parseInt( inputsP2[4] ), 0, 0,
```

This means your bot doesn't know when the game is about to end.

You can track potion counts by comparing each player's score with their score from the previous turn. A score increase during normal gameplay indicates that the player brewed a potion.

```haxe
if( myScore > previousMyScore ) myPotions++;
if( opponentScore > previousOpponentScore ) opponentPotions++;
```

Once you have that information, you can apply different strategies throughout the game.

| Phase | Main objective |
|---|---|
| Opening | Acquire efficient spells and build production capacity |
| Midgame | Maximize points per turn and compete for valuable potions |
| Endgame | Maximize the final score difference |
| Opponent has 5 potions | Calculate whether the opponent can finish immediately |
| You have 5 potions | Decide whether finishing now actually wins |

Importantly, **brewing your sixth potion is not necessarily desirable**.

If you are behind, you might need to prepare a more expensive sixth potion rather than finish immediately and lose.

Once a simulated state reaches the end of the game, stop expanding it and evaluate it using the actual scoring rules:

```haxe
final finalScore = p1Score + p1Inv1 + p1Inv2 + p1Inv3;
```

Ideally, compare this against the opponent's projected final score.

## 4. Opponent Modeling

**Priority: High**

You already parse and store the opponent's entire inventory, score and spells. However, none of this information influences the search.

Effectively, your bot plays a single-player optimization game.

I wouldn't immediately implement a full minimax search. That would increase the branching factor considerably.

Instead, I would implement a lightweight opponent prediction system.

### Calculate potion arrival times

Estimate how many turns each player needs to brew each available potion.

For example:

| Potion | Price | My turns | Opponent turns | Opportunity |
|---|---:|---:|---:|---|
| A | 20 | 4 | 2 | Unlikely |
| B | 16 | 2 | 3 | Excellent |
| C | 13 | 2 | 2 | Contested |
| D | 10 | 1 | 5 | Safe |
| E | 18 | 5 | 6 | Possible |

Your current search might prepare potion A because it gives the highest reward, even though the opponent is likely to brew it first.

I would penalize plans targeting potions that the opponent can obtain substantially earlier.

An important detail of the rules: if both players brew the same potion on the same turn, both receive the reward. Therefore, equal arrival times should not be considered a lost race.

### Predict the opponent's next action

A relatively cheap version would look at:

- Which potions can the opponent brew immediately?
- Which potions can they brew after one cast?
- Which ingredients are they currently producing?
- Can they finish the game within the next two turns?
- Is there a particularly valuable spell that both players want?

This should provide much of the benefit of opponent modeling without requiring a complete two-player simulation.

## 5. Improve Spell Selection

**Priority: High**

Currently, every new spell is worth the same:

```haxe
p1Spells * 0.4
```

But spells differ enormously in quality.

For example:

| Spell delta | Characteristics |
|---|---|
| `[3,0,0,0]` | Strong basic ingredient production |
| `[2,1,0,0]` | Excellent general-purpose production |
| `[0,0,1,0]` | Free access to tier-2 ingredients |
| `[0,0,0,1]` | Free access to tier-3 ingredients |
| `[-2,0,1,0]` | Efficient conversion |
| `[0,-3,0,2]` | Situational conversion |

I would evaluate spells according to:

- **Production efficiency:** How much ingredient value does a cast generate?
- **Accessibility:** How easy is it to obtain the required input ingredients?
- **Repeatability:** Can several conversions be performed in one turn?
- **Synergy:** Does it complement existing spells?
- **Recipe relevance:** Does it produce ingredients required by current potions?
- **Learning cost:** What is the net cost after collecting taxes?
- **Remaining game length:** How many times can the spell realistically be used?

Early in the game, spending a few turns building a strong spell repertoire is often a better investment than rushing the first available potion.

I would experiment with an opening strategy that favors acquiring several efficient spells, then gradually reduces the learning bonus as the game progresses. The optimal number should be determined through self-play rather than hardcoded.

## 6. Search Performance

**Priority: High**

Your implementation creates a considerable number of temporary objects for every simulated action.

For example, `executeCast()` allocates:

- A new action array.
- A new `Action` object representing the exhausted spell.
- A new `State`.
- A new `Command`.

It also iterates over all available actions, including opponent spells.

With a beam width of 1,000, this becomes expensive, especially on the JavaScript target.

### Use bitmasks for spell state

The properties of a spell generally don't change. Only its availability changes.

Instead of cloning action objects, store the spell definitions separately and represent their status with bitmasks.

Conceptually:

```haxe
class SearchState {
    public var inventory:Int;
    public var knownSpells:Int;
    public var exhaustedSpells:Int;
    public var availablePotions:Int;
    public var availableTome:Int;
    public var score:Float;
    public var firstCommand:Command;
}
```

Casting becomes a bitwise operation:

```haxe
exhaustedSpells |= 1 << spellIndex;
```

Resting becomes:

```haxe
exhaustedSpells = 0;
```

You would need multiple masks or another suitable representation when exceeding 32 spell positions, particularly on JavaScript.

### Precompute inventory transitions

This is probably the most interesting optimization for this particular game.

The inventory has only four ingredient types and a maximum capacity of ten.

The total number of valid inventory combinations is:

\[
\binom{10+4}{4} = 1001
\]

**There are only 1,001 possible inventories.**

This makes it possible to precompute almost every cast and brew transition.

For example:

```haxe
nextInventory[inventoryId][spellId][times]
```

The result would be either:

- The new inventory ID.
- `-1` if the action is illegal.

You could also precompute:

- Which potions are brewable.
- The maximum repeat count of every spell.
- Ingredient values.
- Recipe deficits.
- Endgame inventory scores.

Instead of repeatedly performing inventory arithmetic and legality checks, the search would mostly perform array lookups.

The game gives you **1,000 ms on the first turn**, compared with 50 ms on subsequent turns.

Your current implementation uses 47 ms even on the first turn. That extra initialization time would be perfect for building these tables.

### Eliminate duplicate states

Your beam currently allows multiple equivalent states.

For example, given two compatible spells:

```text
CAST A → CAST B
CAST B → CAST A
```

Both paths can lead to exactly the same inventory and exhausted spells.

There is no benefit in exploring both further.

I would implement a transposition table for each search depth, using a key containing:

- Inventory ID.
- Known spells.
- Exhausted spells.
- Remaining potions.
- Remaining tome spells and relevant tax information.
- Potion counts and other decision-relevant game information.

For equivalent states, retain the one with the best accumulated reward.

This would increase the effective beam width without increasing the number of states being explored.

### Use a bounded priority queue

[BeamSearch.hx:22-40](src/game/contexts/BeamSearch.hx#L22)

Currently, you insert every generated child into a max heap and subsequently extract the best 1,000.

An alternative is a **bounded min heap** containing only the best 1,000 candidates.

```text
If heap contains fewer than K states:
    Insert candidate

Otherwise, if candidate is better than the worst retained state:
    Replace the worst state
```

This limits memory usage and avoids maintaining a heap of thousands of candidates that will never be expanded.

I would benchmark this against a partial-selection algorithm as well.

### Avoid storing complete parent chains

You currently retain every parent state so that you can walk back to the first action:

```haxe
while( winnerState.depth > 1 )
    winnerState = winnerState.parent;
```

For the submission version, you only need to remember the first command.

```haxe
child.firstCommand =
    parent.depth == 0
        ? currentCommand
        : parent.firstCommand;
```

This allows previous search layers to be discarded much earlier. Complete parent chains could remain available in a debug build.

## 7. Time Management

Your current response budget is:

```haxe
public static inline var RESPONSE_TIME = 50 / 1000 * 0.94;
```

That leaves only 3 ms of safety margin.

There is another issue in [BeamSearch.hx:23-41](src/game/contexts/BeamSearch.hx#L23): when the deadline is reached during expansion, the algorithm still extracts up to 1,000 states from the priority queue and replaces the previous search layer with an incomplete one.

I would change the search to use iterative deepening with a saved result from the last fully completed layer.

```text
Generate a legal fallback command

While enough time remains:
    Expand current layer
    If deadline reached:
        Return last completed result

    Select best candidates
    Save best result

Return best result
```

This prevents partially explored layers from unnecessarily influencing the final decision.

It would also be worth experimenting with different beam widths.

| Beam width | Expected characteristics |
|---:|---|
| 100 | Deep search, aggressive pruning |
| 250 | More depth, moderate diversity |
| 500 | Balanced candidate |
| 1,000 | Current implementation |
| 2,000 | Greater diversity, shallower search |

A larger beam is not necessarily better. Being able to see an additional brewing opportunity several turns ahead may be more valuable than exploring hundreds of similar states.

## 8. Consider a C++ Target

Given your recent work with `reflaxe.CPP`, this challenge would be a particularly interesting candidate for comparing JavaScript and C++ performance while retaining Haxe as the source language.

Your current [build_codingame.hxml](build_codingame.hxml) generates JavaScript.

I would keep that target and add a C++ build for comparison.

However, I would optimize the state representation first. Generating C++ from an allocation-heavy implementation does not automatically guarantee better performance, particularly when shared pointers and container allocations are involved.

The combination I would aim for is:

- Haxe source.
- JavaScript and C++ submission targets.
- Precomputed inventory transitions.
- Compact search states.
- Bitmasks.
- Reusable search buffers.
- Minimal allocation inside the search loop.

Then compare actual search depths and evaluated nodes per millisecond.

## 9. Existing Unit Tests

I ran your Buddy tests using the Haxe interpreter.

**Results: 14 tests, 12 passed, 2 failed.**

The JavaScript submission also passed Haxe type-checking.

### INPUT_ACTIONS_6

Expected:

```text
CAST 78, CAST 79, BREW 52, REST, CAST 79, BREW 51
```

Actual:

```text
CAST 78, CAST 79, REST, BREW 52, CAST 78,
REST, CAST 79, CAST 78, REST, BREW 51
```

The bot took ten turns instead of six.

### INPUT_ACTIONS_9

Expected:

```text
LEARN 88, CAST 88 2, BREW 51
```

Actual:

```text
LEARN 88, CAST 78, REST, CAST 88 2, REST, BREW 51
```

The bot took six turns instead of three.

Both results are consistent with the evaluation function rewarding unnecessary inventory accumulation and resting. The tests are also time-dependent, so results can vary between runs and targets.

I would add deterministic tests for:

- Resting at the root of a newly parsed game state.
- Learning a spell with a positive tax reward.
- Learning while near the inventory capacity.
- Casting a previously expensive learned spell with zero tier-0 ingredients.
- Resting without increasing the number of known spells.
- Brewing the sixth potion.
- Maximizing points on the final turn.
- Choosing between a contested and an uncontested potion.

For search tests, I would use a fixed search depth or node budget instead of a wall-clock deadline.

## 10. Recommended Development Roadmap

I would develop the improved bot incrementally, keeping the original as a benchmark opponent.

| Version | Improvement | Expected impact | Effort |
|---|---|---|---|
| V1 | Fix REST, LEARN and casting simulation | Very high | Low |
| V2 | Track potion counts and implement endgame scoring | Very high | Low |
| V3 | Improve evaluation and temporal rewards | Very high | Medium |
| V4 | Improve spell selection and opening strategy | High | Medium |
| V5 | Add duplicate-state elimination | High | Medium |
| V6 | Precompute inventory transitions and introduce bitmasks | High | High |
| V7 | Add opponent potion arrival predictions | High | Medium |
| V8 | Optimize beam width and time management | Medium | Medium |
| V9 | Compare JavaScript and C++ targets | Potentially high | Medium |
| V10 | Tune evaluation parameters through automated self-play | High | High |

These impact estimates are qualitative, not measured win-rate improvements.

For reliable comparisons, I would use the [official open-source game referee](https://github.com/CodinGame/FallChallenge2020) to play identical seeds with both player positions swapped.

The most useful metrics would be:

- Win rate against the previous version.
- Average final score difference.
- Average turns until the first potion.
- Average turns until the sixth potion.
- Average number of spells learned.
- Average search depth.
- Evaluated nodes per millisecond.
- Number of unnecessary `WAIT` actions.
- Timeout rate.

## My Assessment

Your implementation already has a solid foundation:

- A clean separation between action parsing, game state, commands and search.
- A functioning beam search.
- Support for repeatable spells.
- A custom priority queue.
- A local simulation environment and existing unit tests.

I would **not replace the beam search with Monte Carlo Tree Search or minimax at this stage**. This game has relatively deterministic mechanics, limited inventories and a small number of available recipes, making it particularly suitable for an optimized beam search with a strong evaluation function.

The biggest immediate improvement is likely to come from making your simulation accurately reflect the actual game. At the moment, the search is spending considerable computational effort optimizing a slightly different game from the one it is playing.

No source files were modified, and no new arena submission was made.