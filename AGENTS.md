# Haxe -> C++ for CodinGame — Knowledge & Build Notes

Created: 2026-12-24
Workspace root: `D:\Projekte\CodinGame`

This file records everything learned while setting up Haxe -> C++ via
`SomeRanDev/reflaxe.CPP` and submitting a solution to CodinGame.

---

## 1. Verdict

- Haxe 4.3.7 + reflaxe.CPP can compile Haxe code to C++17 suitable for CodinGame.
- reflaxe.CPP is NOT published on haxelib. It must be installed/used from git.
- CodinGame uses g++ 11.2.0 in **C++20 mode**, language id **`C++`**.
- reflaxe.CPP emits C++17 (`std::optional`, `std::shared_ptr`, `std::deque`,
  string literals, `if constexpr`), which compiles on CodinGame's g++ 11.2.
- CodinGame expects a **single source file**. reflaxe.CPP emits one `.h` + `.cpp`
  per class/module, so a bundling step is required.
- CodinGame code limit is about **100 kB**. Avoid `Dynamic`/`Sys` I/O to keep
  generated output small (~10-25 kB instead of ~109 kB).

---

## 2. Local forks and haxelib setup (IMPORTANT)

Both libraries are forked under `D:\Projekte\Haxe\haxelib_dev\`:

- `reflaxe.CPP` — fork of `SomeRanDev/reflaxe.CPP` (upstream `e07ab05`, Dec 2025)
- `reflaxe` — fork of `SomeRanDev/reflaxe` (branch `local`, based on upstream
  `main` `73a9831`, Mar 2026)

Haxelib dev mappings on this machine:

```
haxelib dev reflaxe.cpp D:/Projekte/Haxe/haxelib_dev/reflaxe.CPP
haxelib dev reflaxe D:/Projekte/Haxe/haxelib_dev/reflaxe
```

`haxelib list` should show `reflaxe.cpp: git [dev:...]` and
`reflaxe: git [dev:...]`. The `reflaxe` dev mapping matters for running
reflaxe's own tests with `-lib reflaxe`.

Note: `-lib reflaxe.cpp` in puzzle hxmls resolves its `reflaxe` dependency from
`reflaxe.CPP/haxelib.json` (`git:https://github.com/SomeRanDev/reflaxe`), which
currently resolves to the installed git checkout at
`D:/Programs/Coding/HaxeToolkit/haxe/lib/reflaxe/git` (pinned `3ec70a8`), not
the dev fork. That pinned checkout works for CodinGame builds, but it lacks the
`RemovePureExpressions` preprocessor added in newer reflaxe main. To also use
the fixed reflaxe fork in a puzzle build, add
`-cp D:/Projekte/Haxe/haxelib_dev/reflaxe/src` at the end of the cxx hxml
(later `-cp` entries take precedence in Haxe's classpath).

The old temporary clones at
`C:\Users\Neo\AppData\Local\Temp\kilo\reflaxe_eval\reflaxe{,.CPP}` are no
longer the source of truth; use the forks above.

Fork fixes already applied:

- `reflaxe`: fixed `RemovePureExpressionsImpl` (inverted `hasSideEffects` for
  compound expressions, missing `TFor`, and `TContinue` dropping previously
  accumulated statements); regression tests in `test/MyClass.hx` and
  `test/testlang/MyClass.testout`.
- `reflaxe.CPP`: forward declarations for named anonymous typedefs
  (`StdTypes.h` `Iterable`/`Iterator`), `HxArray` `<algorithm>` include, and
  `Array` -> `Iterable` iterator adapter (`Anon.hx`
  `haxe::make_iterator_from_object`). All 46 unit-test intended snapshots were
  refreshed.

---

## 3. Shared CodinGame shim (`codingame_extension/CodinGame.hx`)

Add a `#elseif cxx` branch. This avoids several reflaxe.CPP problems:

- A function taking `Dynamic` generates invalid C++
  `template<typename Dyn1, typename Dyn2>` with one argument (reflaxe.CPP bug in
  `Dynamic.addFunc` re-compiling arg types; `cxx.DynamicToString` avoids it).
- `Sys.stdin()` / `Sys.stdout()` pull in `haxe.io.Input` -> `haxe.io.Error` ->
  `Dynamic`, which makes reflaxe.CPP emit ~22 dynamic wrapper headers (~54 kB)
  and reflection code. Direct `std::cin`/`std::cout`/`std::cerr` avoids all of it.
- The generic `sys` branch writes `printErr` to stdout; the cxx branch correctly
  writes to `std::cerr`.

Current working implementation:

```haxe
package;
/**
 * ...
 * @author Tom Hortobágyi
 */
class CodinGame
{
	#if nodejs
	// ... unchanged ...
	#elseif js
	// ... unchanged ...
	#elseif php
	// ... unchanged ...
	#elseif python
	// ... unchanged ...
	#elseif lua
	// ... unchanged ...
	#elseif interp
	// ... unchanged ...
	#elseif ucpp
	// ... unchanged ...
	#elseif cxx
	static public function print(output:cxx.DynamicToString):Void {
		untyped __cpp__("std::cout << {0} << std::endl", Std.string(output));
	}
	static public function printErr(output:cxx.DynamicToString):Void {
		untyped __cpp__("std::cerr << {0} << std::endl", Std.string(output));
	}
	static public inline function readline():String {
		var result:String = "";
		untyped __cpp__("std::getline(std::cin, {0})", result);
		return result;
	}
	#elseif sys
	// ... unchanged ...
	#else
	// ... unchanged ...
	#end
}
```

Conditional metadata on the class is required for the `<iostream>` include
because the inline `readline()` and print functions in `CodinGame.h` use
`std::cin`/`std::cout`:

```haxe
#if cxx
@:headerInclude("iostream", true)
#end
class CodinGame
```

The full current file already has these changes.

---

## 4. Haxe-level pitfalls and fixes

### 4.1 `Std.parseInt` / `Null<Int>` in arrays

`Std.parseInt` returns `Null<Int>`, which reflaxe.CPP maps to
`std::optional<int>`. Code like:

```haxe
final temperatures = [for( input in inputs ) if( input != "" ) parseInt( input )];
process( temperatures ); // process(temperatures:Array<Int>)
```

generated a `std::deque<std::optional<int>>` local passed to
`process(std::shared_ptr<std::deque<int>>)` -> C++ type mismatch.

Fix: unwrap to non-null, e.g.:

```haxe
final temperatures = [for( input in inputs ) if( input != "" ) parseInt( input ) ?? 0];
```

For valid input the fallback value is irrelevant; it only satisfies the type.
Other patterns: guard with `if(value != null)` and use a non-null local, or
avoid `Array<Int>` inference from `Null<Int>` expressions.

### 4.2 `if` branch bodies disappearing (`RemovePureExpressions` regression)

Upstream reflaxe `main` added `RemovePureExpressionsImpl` with three bugs:

- compound-expression side-effect detection returned the inverted purity value
  (`return isPure;` in `hasSideEffects` should be `return !isPure;`);
- `TFor` was missing from the compound-expression cases;
- `TContinue` called `blockElement([], tail)`, discarding statements already
  accumulated earlier in the same block.

This silently deleted side-effecting `if` branches (e.g.
`if (x == 6) while (e < 3) e++;` or `for` loops) and statements before
`continue` (e.g. `if (i == 1) { q = 99; continue; }`).

Fixed in the reflaxe fork:
`D:\Projekte\Haxe\haxelib_dev\reflaxe\src\reflaxe\preprocessors\implementations\RemovePureExpressionsImpl.hx`.
Regression tests live in that fork's `test/MyClass.hx` (`testIfWithSideEffects`,
`testContinue`, `testPureRemoved`) with snapshot
`test/testlang/MyClass.testout`. The old workaround was pinning reflaxe to
`3ec70a8` (which is still what the installed git checkout in
`D:/Programs/Coding/HaxeToolkit/haxe/lib/reflaxe/git` points to).

### 4.3 Windows classpath backslashes

On Windows, using absolute `-cp C:\...` paths with backslashes caused Haxe's
macro context to resolve standard library overrides incorrectly (ambiguous
`Math.isFinite`, `Sys` missing `getEnv`). Use **forward slashes** (or relative
paths) in hxml `-cp` entries:

```
-cp D:/Projekte/Haxe/haxelib_dev/reflaxe.CPP/std
```

### 4.4 `using Lambda` / `StdTypes.h` on g++ 11 (fixed in reflaxe.CPP fork)

Historical failure: Haxe's `StdTypes.hx` defines `Iterable` before `Iterator`,
and reflaxe.CPP emitted named anonymous typedefs in that order. `Iterable`
declares `std::function<std::shared_ptr<Iterator<T>>()>`, so g++ 11 rejected
`StdTypes.h` with `there are no arguments to 'Iterator' that depend on a
template parameter` (MSVC accepts it via deferred lookup). Any use of `Lambda`
(e.g. `Array.fold`) pulled `StdTypes.h` into the bundle. `HxArray.h` also
called `std::find` without `#include <algorithm>`, and converting `Array` to
`Iterable<T>` called a nonexistent `.iterator()` C++ member on `std::deque`.

Fixed in `D:\Projekte\Haxe\haxelib_dev\reflaxe.CPP`:

- `src/cxxcompiler/Compiler.hx`: emit forward declarations for named anonymous
  typedefs (`struct Iterable;`, `struct Iterator;`) at the top of the header
  before their definitions.
- `std/cxx/_std/Array.hx`: added `@:headerInclude("algorithm", true)` to
  `HxArray`.
- `src/cxxcompiler/subcompilers/Anon.hx`: generated `Iterable` auto-constructor
  calls `haxe::make_iterator_from_object<Iterator<T>>(o)`, with an adapter for
  `std::shared_ptr<std::deque<E>>`/`std::deque<E>*`; `_AnonUtils.h` now includes
  `<deque>` and `<type_traits>`.

`using Lambda`, `array.fold(...)`, and `array.indexOf(...)` now compile on
g++ 11 / CodinGame. The declarative `Main.hx` in
`solo - code golf/The Descent` passes all 5 `the-descent-codesize` testcases.

Reflaxe.CPP unit tests: run `haxe Test.hxml` from
`D:\Projekte\Haxe\haxelib_dev\reflaxe.CPP` (46/46 pass). When changing generated
code, refresh snapshots with `haxe Test.hxml update-intended nocompile`, then
refresh the platform-specific `Sys` snapshots with
`haxe Test.hxml update-intended test=Sys simulate=Linux nocompile` and
`simulate=Mac`.

---

## 5. Compiling a puzzle to C++

Example cxx section (used by `solo - code golf/The Descent`):

```hxml
--no-opt
-cp D:/Projekte/Haxe/haxelib_dev/reflaxe.CPP/std
-cp D:/Projekte/Haxe/haxelib_dev/reflaxe.CPP/std/cxx/_std
-lib reflaxe.cpp
-cp ../../codingame_extension
-cp src
-D cxx-no-null-warnings
-D cpp-output=dest/cxx
-main Main
--cmd haxe -cp ../../tools --run BundleCpp dest/cxx dest/app.cpp
```

Notes:
- `haxelib dev reflaxe.cpp D:/Projekte/Haxe/haxelib_dev/reflaxe.CPP` must be set
  so `-lib reflaxe.cpp` loads the fork's compiler source.
- The explicit `std` `-cp` paths must point to the fork
  (`D:/Projekte/Haxe/haxelib_dev/reflaxe.CPP/std` and `std/cxx/_std`), otherwise
  old installed std headers (e.g. `HxArray.h` without `<algorithm>`) are used.
- `extraParams.hxml` from reflaxe.CPP defines `-D cxx`, `-D reflaxe.cpp`,
  `-D retain-untyped-meta`, and runs `CompilerInit.Start()`.
- Do not add `-D analyzer-optimize` or `--dce full` to the cxx section; upstream
  reflaxe.CPP tests use `--no-opt`.
- Output goes to `<cpp-output>/include/*.h` and `<cpp-output>/src/*.cpp`;
  `src/_main_.cpp` contains the C++ `main()`.
- `tools/BundleCpp.hx` is the maintained single-file bundler
  (`haxe -cp ../../tools --run BundleCpp <cpp-output-dir> dest/app.cpp`).

---

## 6. Single-file bundling

CodinGame accepts one source file. reflaxe.CPP's generated header include graph
must be preserved: class headers include their `dynamic/...` wrapper at the
bottom, so reordering headers/dependencies breaks. Correct approach: recursively
inline local `#include` directives **in place**, skip `#pragma once`, then
concatenate all sources after headers.

Working script (saved temporarily at
`C:\Users\Neo\AppData\Local\Temp\kilo\reflaxe_eval\bundle_cpp.py`; `tools/BundleCpp.hx`
is the maintained Haxe version used by puzzle `build.hxml` files):

```python
import re
import sys
from pathlib import Path

INCLUDE_RE = re.compile(r'^\s*#\s*include\s*[<"]([^>"]+)[>"]')


def main():
    out_root = Path(sys.argv[1])
    dest = Path(sys.argv[2])
    inc_dir = out_root / "include"
    src_dir = out_root / "src"

    headers = sorted(p for p in inc_dir.rglob("*") if p.is_file())
    sources = sorted(p for p in src_dir.rglob("*") if p.is_file() and p.suffix == ".cpp")

    known = {}
    for p in headers:
        known[p.relative_to(inc_dir).as_posix()] = p
    for p in headers:
        known.setdefault(p.name, p)

    emitted = set()
    output = []

    def emit(path, is_source=False):
        if path.suffix == ".h" and path in emitted:
            return
        if path.suffix == ".h":
            emitted.add(path)
        if is_source:
            rel = path.relative_to(src_dir).as_posix()
            output.append(f"// --- src/{rel} ---")
        else:
            rel = path.relative_to(inc_dir).as_posix()
            output.append(f"// --- {rel} ---")
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.strip().startswith("#pragma once"):
                continue
            m = INCLUDE_RE.match(line)
            if m:
                target = known.get(m.group(1))
                if target is not None:
                    emit(target)
                    continue
            output.append(line)
        output.append("")

    for p in sources:
        emit(p, True)

    content = "\n".join(output) + "\n"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(content, encoding="utf-8", newline="\n")
    print(f"Wrote {dest} ({len(content)} chars, {content.count(chr(10))} lines)")


if __name__ == "__main__":
    main()
```

Usage:

```
python bundle_cpp.py <cpp-output-dir> dest/app.cpp
```

Verify locally with MSVC (BuildTools 2022 is installed) using a `vcvars64.bat`
cmd shell:

```
cl /nologo /std:c++17 /EHsc dest\app.cpp /Fe:app.exe /Fo:.
```

---

## 7. CodinGame API workflow

- Skill: `codingame` (available in Kilo).
- Token: `~/.config/codingame/token` — never print or commit it.
- API base: `https://www.codingame.com/api/v1`
- `llms.txt` docs: https://www.codingame.com/llms.txt (the REST API docs; no
  separate CodinGame MCP server is registered, the skill/token drives the API).
- The API exposes 148 playable puzzles: 101 bot-programming, 20 optimization,
  27 code-golf. Classic/arcade puzzles are listed only; API refuses them with
  403 `arcade-game`. They must be played manually on the website.
- Easy API-friendly test puzzle: `temperature-code-golf` (Temperatures), 6
  testcases, direct output comparison, C++ supported.

Testcase run (code golf / optimization with output comparison):

```
POST /puzzles/<pretty_id>/test-games
Content-Type: application/json
Authorization: Bearer <token>

{"language": "C++", "code": "<entire app.cpp>", "testcase": 1}
```

Some puzzles return `200` with `{status, success, found, expected, error,
timeout}` immediately; others (e.g. `the-descent-codesize`) return `202` with a
`test_game_id` and a text log. Poll `GET /test-games/<id>?wait=30` until
`status: done` (or `status: failed`). Run one at a time.
PowerShell `Invoke-RestMethod` with byte bodies caused a "code must be a string"
400; using Python `urllib.request` with `json.dumps` worked reliably.
Note: `the-descent` is a classic arcade puzzle (API refuses it with 403
`arcade-game`); `the-descent-codesize` is the API-playable code golf version.

Submit:

```
POST /puzzles/<pretty_id>/submissions
{"language": "C++", "code": "<entire app.cpp>"}
```

Response `201` with `submission_id` and `progress_url`.

Poll progress:

```
GET /puzzles/<pretty_id>/progress
```

`in_progress` may initially look false without score/rank/criteria; wait a few
seconds and query again. Final fields for code golf include `score`, `rank`,
`total`, `criteria` (`Code size`), `criteria_score`.

---

## 8. Temperatures result (proof of concept)

- Puzzle: `temperature-code-golf` (Temperatures)
- Files changed:
  - `codingame_extension/CodinGame.hx` — added cxx branch + conditional
    `@:headerInclude("iostream", true)`.
  - `solo - code golf/Temperatures/src/Main.hx` — `parseInt(input) ?? 0`.
  - `solo - code golf/Temperatures/dest/app.cpp` — generated single-file C++.
- Generated C++: **10,499 chars / 468 lines**.
- Local: MSVC C++17 compile OK; all six sample cases and Haxe unit tests passed.
- CodinGame API: testcases 1-6 all `success: true`.
- Submission ID: `42095377`, language `C++`.
- Result: **score 100.0**, **criteria Code size = 10,497**, **rank 28,899 / 33,222**
  (at submission time).

The Descent (code golf, `the-descent-codesize`):

- Declarative `Lambda` solution (`Array.fold`/`indexOf`) in
  `solo - code golf/The Descent/src/Main.hx` compiles with the fixed
  reflaxe.CPP fork; bundled `dest/app.cpp` is 17,177 chars / 780 lines.
- All five public testcases pass through the API (`scores: 0=1`, no `error`).

---

## 9. Quick checklist for a new puzzle

1. Create/copy puzzle folder under `solo - ...` or `multi - ...`.
2. Ensure `codingame_extension/CodinGame.hx` still has the cxx branch.
3. Ensure haxelib dev mappings point at the forks:
   `haxelib dev reflaxe.cpp D:/Projekte/Haxe/haxelib_dev/reflaxe.CPP` and
   `haxelib dev reflaxe D:/Projekte/Haxe/haxelib_dev/reflaxe`.
4. Create/run the cxx hxml with fork std `-cp` paths, forward-slash paths, and
   `--no-opt`.
5. Bundle output with `BundleCpp` (`tools/BundleCpp.hx`) into `dest/app.cpp`.
6. Compile locally with MSVC, run reflaxe.CPP unit tests if you touched the
   compiler, and/or run CodinGame testcases through the API.
7. For API-submittable puzzle: run all public testcases, then submit and poll
   `/progress` until results appear.
