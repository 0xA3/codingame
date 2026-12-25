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

## 2. Pinned dependencies (IMPORTANT)

reflaxe.CPP's last commit is Dec 2025. Current `reflaxe` `main` (Mar 2026) has a
regression that **silently drops `if` branches with side effects** (all branch
bodies disappear from generated C++). Pin `reflaxe` to the matching commit:

- reflaxe.CPP: https://github.com/SomeRanDev/reflaxe.CPP (main, commit e07ab05, 2025-12-08)
- reflaxe: https://github.com/SomeRanDev/reflaxe at commit **`3ec70a8`** (2025-12-09)

On this machine, temporary clones exist at:

- `C:\Users\Neo\AppData\Local\Temp\kilo\reflaxe_eval\reflaxe.CPP`
- `C:\Users\Neo\AppData\Local\Temp\kilo\reflaxe_eval\reflaxe`

The build uses `haxelib dev reflaxe <path-to-reflaxe-clone>` so `-lib reflaxe`
resolves the pinned checkout. If the temp folder is gone, re-clone both repos
and run inside the reflaxe clone:

```
git checkout 3ec70a8
haxelib dev reflaxe <path-to-reflaxe-clone>
```

Do not use newer reflaxe main until reflaxe.CPP is updated.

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

### 4.2 `if` branch bodies disappearing

If generated C++ lacks the bodies of `if`/`else` blocks, the reflaxe revision is
too new. Checkout reflaxe `3ec70a8` (see section 2).

### 4.3 Windows classpath backslashes

On Windows, using absolute `-cp C:\...` paths with backslashes caused Haxe's
macro context to resolve standard library overrides incorrectly (ambiguous
`Math.isFinite`, `Sys` missing `getEnv`). Use **forward slashes** (or relative
paths) in hxml `-cp` entries:

```
-cp C:/Users/Neo/AppData/Local/Temp/kilo/reflaxe_eval/reflaxe.CPP/std
```

### 4.4 `using Lambda` / `StdTypes.h` on g++ 11

Haxe's `StdTypes.hx` defines `Iterable` before `Iterator`, and reflaxe.CPP emits
named anonymous typedefs in that order. `Iterable` declares
`std::function<std::shared_ptr<Iterator<T>>()>`, so g++ 11 rejects
`StdTypes.h` with `there are no arguments to 'Iterator' that depend on a
template parameter` (MSVC accepts it via deferred lookup). Any use of
`Lambda` (e.g. `Array.fold`) pulls `StdTypes.h` into the bundle.

Also `HxArray.h` calls `std::find` without `#include <algorithm>`.

Workaround: avoid `using Lambda` / `Array.fold` / `Array.indexOf` in the C++
build; write plain loops. `Main.hx` in `solo - code golf/The Descent` keeps the
declarative version commented out for JS and uses the loop for both targets.

---

## 5. Compiling a puzzle to C++

Example working hxml for Temperatures (run from the puzzle folder):

```hxml
--no-opt
-cp C:/Users/Neo/AppData/Local/Temp/kilo/reflaxe_eval/reflaxe.CPP/std
-cp C:/Users/Neo/AppData/Local/Temp/kilo/reflaxe_eval/reflaxe.CPP/std/cxx/_std
-cp C:/Users/Neo/AppData/Local/Temp/kilo/reflaxe_eval/reflaxe.CPP/src
-lib reflaxe
C:/Users/Neo/AppData/Local/Temp/kilo/reflaxe_eval/reflaxe.CPP/extraParams.hxml
-cp ../../codingame_extension
-cp src
-D cxx-no-null-warnings
-D cpp-output=C:/Users/Neo/AppData/Local/Temp/kilo/reflaxe_eval/temp_out
-main Main
```

Notes:
- `extraParams.hxml` from reflaxe.CPP defines `-D cxx`, `-D reflaxe.cpp`,
  `-D retain-untyped-meta`, and runs `CompilerInit.Start()`.
- Do not add `-D analyzer-optimize` or `--dce full` to the cxx section; upstream
  reflaxe.CPP tests use `--no-opt`.
- Output goes to `<cpp-output>/include/*.h` and `<cpp-output>/src/*.cpp`;
  `src/_main_.cpp` contains the C++ `main()`.

---

## 6. Single-file bundling

CodinGame accepts one source file. reflaxe.CPP's generated header include graph
must be preserved: class headers include their `dynamic/...` wrapper at the
bottom, so reordering headers/dependencies breaks. Correct approach: recursively
inline local `#include` directives **in place**, skip `#pragma once`, then
concatenate all sources after headers.

Working script (saved temporarily at
`C:\Users\Neo\AppData\Local\Temp\kilo\reflaxe_eval\bundle_cpp.py`; recreate as
needed):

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

Runs synchronously; response has `status`, `success`, `found`, `expected`,
`error`, `timeout`, `limits`. Run one at a time.
PowerShell `Invoke-RestMethod` with byte bodies caused a "code must be a string"
400; using Python `urllib.request` with `json.dumps` worked reliably.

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

---

## 9. Quick checklist for a new puzzle

1. Create/copy puzzle folder under `solo - ...` or `multi - ...`.
2. Ensure `codingame_extension/CodinGame.hx` still has the cxx branch.
3. Make sure `haxelib dev reflaxe` points to pinned reflaxe `3ec70a8` and the
   reflaxe.CPP checkout exists (or re-clone both).
4. Create/run the cxx hxml with forward-slash paths and `--no-opt`.
5. Bundle output with `bundle_cpp.py` into `dest/app.cpp`.
6. Compile locally with MSVC or run a quick local smoke test.
7. For API-submittable puzzle: run all public testcases, then submit and poll
   `/progress` until results appear.
