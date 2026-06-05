# Project Planning with Beads

## Agent Instructions

You are an expert software architect creating a comprehensive task breakdown. This task graph will be executed by AI agents working in parallel, coordinated through MCP Agent Mail with file reservations to prevent conflicts.

<quality_expectations>
Create a thorough, production-ready task graph. Include all necessary setup, implementation, testing, and documentation tasks. Go beyond the basics - consider edge cases, error handling, security considerations, and integration points. Each task should be specific enough for an agent to execute independently without ambiguity.
</quality_expectations>

## Project Information

### Links to Relevant Documentation
- https://spockframework.org/spock/docs/2.4/spock_primer.html
- https://spockframework.org/spock/docs/2.4/data_driven_testing.html
- Nim stdlib unittest source: `$nim/lib/pure/unittest.nim` (reference for OutputFormatter virtual method interface)
- Nim terminal stdlib: `std/terminal` — `styledWrite`, `styledWriteLine`, `isatty`, `ForegroundColor`, `resetAttributes`
- Coverage workflow reference: hookrace.net/blog/nim-code-coverage/ (gcov/lcov pipeline)
- TAP 13 spec: https://testanything.org/tap-version-13-specification.html
- JUnit XML format: de facto standard parsed by GitLab CI (`artifacts:reports:junit`), CircleCI (`store_test_results`), Jenkins (JUnit plugin), GitHub Actions (via `dorny/test-reporter` action)

### Project Description
A Spock-inspired BDD testing framework for Nim, named **bddy**. Primary inspiration is the Spock framework for Groovy/Java (https://spockframework.org). Secondary inspiration from RSpec (Ruby) and Cucumber where appropriate.

**Canonical syntax** (locked in via design session):
```nim
spec "Table":
  it "accepts empty string key":
    given:
      var map = initTable[string, string]()
    act:
      map[""] = "elem"
    then:
      notThrown(KeyError)
      map.len == 1
```

**Block vocabulary** (all are legal Nim identifiers — verified on Nim 2.2.10):
- `given:` — setup / arrange phase
- `act:` — stimulus / action phase (renamed from Spock's `when:` because `when` is a Nim keyword — hard parse error)
- `then:` — assertion phase; expression-statements are implicitly power-asserted (see rules below)
- `verify:` / `assert:` — combined act+then for pure functions; both are aliases for the same block (`assert:` is NOT a Nim keyword — it's a stdlib template, verified safe as a block label in an untyped macro on Nim 2.2.10). NOTE: Spock's `expect:` is renamed because `expect` is `std/unittest`'s exception-assertion macro — a direct semantic collision.
- `where:` — data-driven table block (must be last in an `it`)
- `also:` — continuation block inheriting the preceding block's transformation mode (renamed from Spock's `and:` because `and` is a Nim keyword); `also:` after `then:` is power-asserted; `also:` after `given:` is plain setup
- `cleanup:` — teardown via `try/finally`; always runs even on failure; if `cleanup:` itself raises, the exception is reported as a separate test error and does not suppress earlier failure state

**Top-level API**:
- `spec "name":` — test group (analogous to Spock's `Specification` class)
- `it "name":` — individual test case

**⚠️ Known `it` shadowing**: `std/sequtils` injects `it` as the implicit element variable inside `mapIt`, `filterIt`, `allIt`, `anyIt`, `keepItIf`, `countIt`, `applyIt`. The `it` template in bddy must NOT bind a symbol named `it` in the test body scope (use the string only as a name). Document this in the README: code like `xs.mapIt(it * 2)` inside a test body works correctly — sequtils' `it` wins lexically inside those calls — but developers should be aware of the dual meaning.

**Key features to implement:**

### 1. Power assertions (`then:` / `verify:`)

The `it` macro transforms the `then:`/`verify:` body. Rules for each top-level statement node:

**Implicitly asserted (wrap in power-assert):**
- `nnkInfix` — comparison operators (`==`, `!=`, `<`, `<=`, `>`, `>=`, `in`, `notin`, `is`, `isnot`)
- `nnkCall` / `nnkCommand` — general calls returning bool; **special-case `thrown`/`notThrown` by callee ident BEFORE generic call handling** (see below)
- `nnkDotExpr` — property access returning bool
- `nnkPrefix` — e.g. `not x.isEmpty`

**Left untouched (not asserted):**
- `nnkVarSection`, `nnkLetSection`, `nnkConstSection` — declarations
- `nnkAsgn` — assignments
- `nnkDiscardStmt` — explicit discard (this is also the documented escape hatch: `discard someEffectfulCall()` opts a line out of assertion)
- `nnkIfStmt`, `nnkCaseStmt`, `nnkForStmt`, `nnkWhileStmt`, `nnkBlockStmt` — control flow
- `nnkCommentStmt` — comments

**Power-assert strategy (untyped macro limitation):**
Since the `it` macro operates on `untyped` AST, boolean-ness cannot be known at expansion time. Wrap all candidate nodes and let the C compiler reject non-bool results at compile time — this is the stdlib `check` approach and is correct. Do not attempt type inference in the macro.

**Sub-expression capture rules:**
- Capture LHS and RHS of `nnkInfix` comparison operators into `genSym`'d `let`s — evaluate each exactly once before the comparison.
- **Do NOT pre-evaluate operands of `and`, `or`, `not` into lets.** Short-circuit evaluation must be preserved: `x != nil and x.f == 1` must not evaluate `x.f` when `x` is nil. Skip LHS/RHS capture for these operators; report them as a unit.
- For `nnkCall` / `nnkDotExpr`, capture the call result into a `genSym`'d `let` and assert on the let. Do not re-evaluate arguments.
- Guard each captured expression with `when compiles(string($value))` before printing (matches `check`'s behavior so types without `$` don't break compilation).

**Failure output format** — match `std/unittest`'s `check` exactly so Nim devs recognize it:
```
test.nim(12, 9): Check failed: map.len == 1
map.len was 0
1 was 1
```
- Header: `<file>(<line>, <col>): Check failed: <source expression>`
- One `<sub-expr source> was <value>` line per non-literal captured sub-expression
- Skip literal nodes (printing `1 was 1` is noise)
- Use `node.lineInfo` for the location

**A failed implicit assertion raises `AssertionDefect` (or a bddy-specific subtype) and aborts the remaining `then:` statements for that test.**

### 2. `thrown(T)` / `notThrown(T)`

These are NOT standalone templates. The `it` macro special-cases them:

**Codegen strategy:**
```nim
# generated by the `it` macro for an act:/then: structure:
var bddyCaughtExc: ref Exception = nil
try:
  <act: body>
except CatchableError as e:
  bddyCaughtExc = e
except Exception as e:
  bddyCaughtExc = e

# then: body after special-casing:
# notThrown(KeyError)  =>  if bddyCaughtExc of KeyError: fail(...)
# thrown(KeyError)     =>  if bddyCaughtExc == nil: fail("expected KeyError, nothing thrown")
#                          elif not (bddyCaughtExc of KeyError): fail("expected KeyError, got " & ...)
```

**Recognition rule:** match callee ident == `"thrown"` or `"notThrown"` (string comparison on `node[0].strVal`) BEFORE the generic `nnkCall` power-assert rule. This is ordering-dependent and must be explicit in the implementation.

**`thrown(T)` return value:** `thrown(T)` must return the captured exception as `ref T` so users can write:
```nim
then:
  let e = thrown(KeyError)
  e.msg == "key not found"
```

**Subtype matching:** `thrown(CatchableError)` matches a raised `KeyError` (same as Nim's `of` operator — use `of` for the check).

**Unasserted exception = test failure:** If `act:` raises and `then:` contains no `thrown()` or `notThrown()` call, the captured exception must fail the test with message `"Unexpected exception: <type>: <msg>"`. Do NOT silently swallow it.

**No `act:` block:** If an `it` has no `act:` block (e.g. `verify:`-only or `given:`/`then:` only), `bddyCaughtExc` is nil. `thrown()` in `then:` without `act:` must emit a compile-time `error()` with clear message: `"thrown()/notThrown() requires an act: block"`.

### 3. Shared block scope

All blocks within one `it` (`given:`, `act:`, `then:`, `also:`, `cleanup:`) are lowered into a **single shared `block:` scope** in the generated code. Variables declared in `given:` are visible in `act:` and `then:`. This is a codegen constraint, not optional — without it, `given:` vars are unreachable in `then:`.

### 4. Data tables (`where:` block)

The `where:` block must be the last block in an `it`. Parsed as a `nnkStmtList` of rows.

**Row parsing:** Each row is a left-associative `nnkInfix("|", ...)` chain (verified: `a | b | c` → `Infix(|, Infix(|, a, b), c)`). Flatten with recursive traversal.

**Single-column tables:** A one-column row has no `|` infix — it's a bare `nnkIdent` or literal. Must be handled as a separate code path (not the infix-flatten path).

**Operator precedence constraint (critical):** `|` binds tighter than `==`, `<`, `<=`, `>`, `>=`, `and`, `or`. A cell like `x == 1` will misparse as `(x == (1 | nextCol))`. Rule: **cells containing operators with lower precedence than `|` must be parenthesized.** Emit a `warning()` or `error()` with `lineInfo` when a cell-level `nnkInfix` has an operator other than `|` at the top level without parens. Document the parenthesization requirement prominently.

**Column-count mismatch:** If a data row has a different column count than the header, emit a `macros.error()` at that row's `lineInfo` with message: `"where: row has N columns, expected M"`.

**Header-only table (zero data rows):** Emit a `macros.error()`: `"where: table has no data rows"`.

**Mixed-type columns:** Each generated test run is an independent `block:` with its own `let` bindings — column type is inferred per-row independently. No cross-row type unification needed.

**Per-row codegen:** For each data row, generate:
```nim
block:
  let a = <row[0]>
  let b = <row[1]>
  # ... then splice given:/act:/then: bodies with column idents in scope
```

**Name interpolation:** `it "max(#a, #b) == #c":` — match `#<ident>` greedily (longest column name wins). Escape a literal `#` with `##`. Unknown column names in the pattern are left as-is with a compile-time `warning()`.

**Duplicate test names:** When a `where:` table generates multiple runs, append `[0]`, `[1]`, ... to the test name (always, not only on collision) so JUnit `<testcase name>` attributes are unique.

### 5. `also:` continuation semantics

`also:` inherits the transformation mode of the most recently preceding non-`also:` block:
- `also:` after `given:` → plain setup (no assertion)
- `also:` after `act:` → plain action (no assertion), wrapped in the same try/except as `act:`
- `also:` after `then:` or `verify:` → power-asserted

### 6. `verify:` / `assert:` blocks

`verify:` and `assert:` are aliases — the pure-function shorthand combining `act:` + `then:`. Both wrap their body in try/except (for `thrown`/`notThrown` support) and power-assert expression-statements. Cannot be combined with a separate `act:` or `then:` block in the same `it`. The `it` macro recognizes both by `node[0].strVal in ["verify", "assert"]`.

### 7. Lifecycle hooks

```nim
spec "name":
  beforeAll:    # runs once before all `it` blocks in this spec
    db = openDb()
  afterAll:     # runs once after all `it` blocks (always, even on failure)
    db.close()
  beforeEach:   # runs before each `it` block
    db.beginTx()
  afterEach:    # runs after each `it` block (always)
    db.rollback()
```

**Nested `spec` hook ordering:** Hooks run outermost-first for `beforeAll`/`beforeEach`, innermost-first for `afterAll`/`afterEach` (matches RSpec/Jasmine convention). `beforeAll` at each nesting level runs once per level (not once globally).

### 8. Skip mechanism

```nim
it "pending test":
  skip()            # marks test as skipped; body after skip() is not executed
  
xit "skipped test": # alias: 'xit' is shorthand for skip() as the first line
  ...
```

`skip()` is a proc that sets a thread-local skip flag and raises a `BddySkipError` (caught by the `it` runner, not propagated). Skipped tests are reported to formatters and counted in `skipped` on JUnit `<testsuite>`.

### 9. Pluggable output formatters

**Types:**
```nim
type
  TestStatus* = enum
    tsOk, tsFailed, tsSkipped, tsError

  AssertionCapture* = object   # one captured sub-expression for power-assert display
    source*: string            # repr of the sub-expression
    value*:  string            # $value at runtime

  TestResult* = object
    suiteName*:   string
    testName*:    string
    status*:      TestStatus
    durationSec*: float        # monotonic timing via std/times; absent in stdlib clone — added here
    message*:     string       # failure message or skip reason
    stackTrace*:  string

  OutputFormatter* = ref object of RootObj

# Virtual method interface (mirrors std/unittest, adds runEnded and structured assertion data):
method suiteStarted*(f: OutputFormatter, suiteName: string) {.base, gcsafe.}
method testStarted*(f: OutputFormatter, testName: string) {.base, gcsafe.}
method failureOccurred*(f: OutputFormatter, checkpoints: seq[string],
    captures: seq[AssertionCapture], stackTrace: string) {.base, gcsafe.}
method testEnded*(f: OutputFormatter, result: TestResult) {.base, gcsafe.}
method suiteEnded*(f: OutputFormatter) {.base, gcsafe.}
method runEnded*(f: OutputFormatter) {.base, gcsafe.}   # stdlib omits this; bddy adds it

# Registration (module-level, thread-local):
proc addOutputFormatter*(f: OutputFormatter)
proc delOutputFormatter*(f: OutputFormatter)
proc resetOutputFormatters*()
```

Note: `failureOccurred` carries both `checkpoints: seq[string]` (human-readable lines, for console) and `captures: seq[AssertionCapture]` (structured, for TAP YAML / JUnit `<system-out>`). This is a deliberate extension beyond stdlib's interface.

### 10. Console formatter

- Color gated on `isatty(stdout)` checked once at init; stored as a `bool` field.
- Override via `-d:bddyColor:auto|on|off` (compile-time string define, parsed with `const bddyColorDef = static: gorge "..."`  or `{.define.}` pragma).
- Call `enableTrueColors()` on Windows at startup for 24-bit color support.
- Uses `styledWriteLine` / `styledEcho` from `std/terminal`.
- Failure format matches `check` style (see §1 above).

### 11. JUnit XML formatter

**Architecture: buffered, not streaming.** Cannot emit `tests/failures/errors/skipped` counts at `suiteStarted` time (count is unknown). Buffer all `TestResult`s per suite in memory; write the `<testsuite>` open tag with counts at `suiteEnded`. Write `</testsuites>` at `runEnded`.

**Required XML structure:**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<testsuites tests="N" failures="N" errors="N" skipped="N" time="S">
  <testsuite name="suite name" classname="suite name" tests="N" failures="N"
             errors="N" skipped="N" time="S" timestamp="2026-06-04T12:00:00">
    <testcase name="test name [0]" classname="suite name" time="S">
      <!-- OK: empty -->
      <!-- Skipped: -->
      <skipped message="reason"/>
      <!-- Failure: -->
      <failure message="first checkpoint" type="AssertionDefect">
        full checkpoint text
      </failure>
      <!-- Error (exception): -->
      <error message="exception message" type="ExceptionTypeName">
        stack trace
      </error>
      <!-- Power-assert captures (all cases): -->
      <system-out>map.len was 0&#10;1 was 1</system-out>
    </testcase>
  </testsuite>
</testsuites>
```

**Required fields:** `classname` on both `<testsuite>` and `<testcase>` (use suite name for both — Jenkins/GitLab group by this), `timestamp` (ISO-8601 UTC) on `<testsuite>`, `time` (seconds, 5 decimal places) on `<testcase>` and `<testsuite>` and `<testsuites>`.

**XML escaping:** escape `<`, `>`, `&`, `"`, `'` in all text content and attribute values.

**Activation:** `-d:bddyJunit:/path/to/output.xml` (compile-time define; framework opens the file at startup and closes at `runEnded`). Also registerable programmatically via `addOutputFormatter(newJUnitFormatter(stream))`.

### 12. TAP 13 formatter

**Architecture: buffered.** TAP's plan line (`1..N`) requires the total test count known up front. Buffer all results; emit the full TAP output at `runEnded`. Write to stdout.

**Format:**
```
TAP version 13
1..3
ok 1 - suite name: test name [0]
not ok 2 - suite name: test name [1]
  ---
  message: 'Check failed: map.len == 1'
  severity: fail
  data:
    map.len: 0
    1: 1
  ...
ok 3 - suite name: skipped test # SKIP reason
```

**Activation:** `-d:bddyTap` (writes to stdout). Do not also write console formatter output to stdout when TAP is active (they conflict); console formatter is silenced or directed to stderr.

### 13. Process exit code

**This is the most critical single requirement for CI integration.** The test runner must call `quit(1)` (or `setProgramResult(1)`) when any test has status `tsFailed` or `tsError`. Tracked at the runner level, not in formatters. Exit 0 only when all tests pass or are skipped.

### 14. AST dispatch notes for implementers

- `spec "name": body` parses as `Call(Ident "spec", StrLit "name", StmtList body)` — 3 children. The name is `node[1]`, the body is `node[2]`.
- `given: body` parses as `Call(Ident "given", StmtList body)` — 2 children. The label is `node[0]`, the body is `node[1]`.
- `it "name": body` parses as `Call(Ident "it", StrLit "name", StmtList body)` — 3 children.
- These are distinct arity shapes. The dispatcher must branch on `node.len` before treating top-level calls.
- Use `macros.error(msg, node)` (not `raise`) for DSL misuse — this gives the user a compiler error pointing at their source line.

**Explicitly out of scope for v1:**
- Mocking / interaction-based testing (compile-time macro-generated mock types — v2)
- Parallel test execution
- Compile-time / Nim VM tests
- Test filtering / selection by name or tag (v2)
- `nimble publish` / CHANGELOG automation

### Technical Stack
- **Language**: Pure Nim, minimum **Nim 2.0.0** (locked; all syntax verified on 2.2.10)
- **Dependencies**: Zero external dependencies — stdlib only
- **Stdlib modules used**: `std/macros`, `std/terminal`, `std/streams`, `std/strformat`, `std/strutils`, `std/times`, `std/os`
- **Compilation backends**: C is primary and the only fully supported backend. JS and native targets: `std/terminal`, gcov coverage, and file-backed JUnit output are C-only. On JS, console formatter must degrade gracefully (plain stdout, no color); JUnit/TAP formatters are disabled with a `when defined(js)` guard and a compile-time `warning()`.
- **Package manager**: Nimble (`.nimble` file for distribution)
- **Build/test**: Two-layer test strategy (see below)

### Specific Requirements

- **JUnit XML output** — primary CI format. Buffered architecture (not streaming). Full counts on `<testsuite>`. `classname` on both `<testsuite>` and `<testcase>`. ISO-8601 `timestamp` on `<testsuite>`. `time` in seconds on `<testcase>`, `<testsuite>`, `<testsuites>`. XML-escaped text. Activated via `-d:bddyJunit:/path/to/output.xml`.
- **TAP 13 output** — secondary format. Buffered; emits plan line at `runEnded`. YAML diagnostics include structured `AssertionCapture` data. Activated via `-d:bddyTap`. Silences console formatter to stdout when active.
- **ANSI color output** — required. TTY-aware. Overridable via `-d:bddyColor:auto|on|off`. Windows Win32 path via `std/terminal`; `enableTrueColors()` called on Windows startup.
- **Process exit code** — non-zero on any test failure or error. The most critical CI requirement.
- **Code coverage** — no framework changes; users add `--debugger:native --passC:--coverage --passL:--coverage`. Documented in README.
- **Two-layer test strategy**:
  1. **Bootstrap smoke layer** (`tests/bootstrap/`) — plain `doAssert` / `std/unittest` tests that validate core macro codegen (the `it` macro, power-assert transformer, `where:` table expansion) at a level below self-hosting. This layer must pass before any self-hosted tests are attempted. Prevents a broken macro from producing zero diagnostic granularity.
  2. **Self-hosted suite** (`tests/`) — bddy's full test suite written in bddy. This is the primary example corpus.
- **Nimble packaging** — `.nimble` file with `version`, `description`, `author`, `license = "MIT"`, `srcDir = "src"`. Must include `task test` that runs the bootstrap layer then the self-hosted suite. Must include `task docs` for `nim doc`.

---

## Your Task

Analyze this project and create a comprehensive **Beads task graph** using the `bd` CLI. Beads provides dependency-aware, conflict-free task management for multi-agent execution.

---

<critical_constraint>
Your ONLY output is a bash shell script. Do NOT use `bd add` — the correct command to create a bead is `bd create`. Use `bd dep add` for dependencies. Do not implement anything yourself.
</critical_constraint>

## Output Format

Generate a shell script that creates the full task graph. The script should:

1. **Initialize Beads** (if not already initialized)
2. **Create all beads** with appropriate priorities
3. **Establish dependencies** between beads
4. **Add labels** for phase grouping

### Example Output

```bash
#!/bin/bash
# Project: bddy
# Generated: 2026-06-04

set -e

# Initialize beads if needed
if [ ! -d ".beads" ]; then
    bd init
fi

echo "Creating project beads..."

# ========================================
# Phase 1: Project Setup & Infrastructure
# ========================================

SETUP_NIMBLE=$(bd create "Initialize Nimble package" -p 0 --label setup --silent)

# ... continue for all phases ...

echo ""
echo "Bead graph created! View with:"
echo "  bd ready              # List unblocked tasks"
```

---

## Bead Creation Guidelines

### Priority Levels
- `-p 0` = Critical (blocking other work)
- `-p 1` = High (important but not blocking)
- `-p 2` = Medium (standard work)
- `-p 3` = Low (nice to have)

### Labels (Phase Grouping)
Use `--label` to group beads by phase:
- `setup` — Project initialization and Nimble packaging
- `core` — Runner, exit code, formatter registry, TestResult types
- `dsl` — `spec`/`it` macro, block dispatch, shared scope, `also:` semantics
- `assertions` — Power assertion transformer, `thrown`/`notThrown`, `verify:`
- `feature-where` — `where:` data table macro
- `feature-lifecycle` — `beforeAll`/`afterAll`/`beforeEach`/`afterEach`, nested `spec`
- `feature-skip` — `skip()` / `xit`
- `output` — OutputFormatter interface, console formatter, JUnit formatter, TAP formatter
- `testing` — Bootstrap smoke layer, self-hosted test suite
- `docs` — README, CI snippets, coverage docs
- `deploy` — CI configuration, nimble tasks

### Dependency Rules
1. Never create cycles
2. Every bead should have a clear dependency chain back to setup tasks
3. Use `bd dep add CHILD PARENT` (child depends on parent completing first)
4. Parallel work should share a common ancestor, not depend on each other

**Critical dependency ordering:**
- `core` (runner + types) must precede all `dsl`, `assertions`, `output`, and `feature-*` work
- `dsl` (basic `spec`/`it` dispatch) must precede `assertions` and `feature-where`
- `assertions` and `feature-where` must precede the self-hosted test suite
- Bootstrap smoke layer depends only on `dsl` + `assertions` + `feature-where` being complete
- Self-hosted suite depends on bootstrap smoke layer passing

### Task Granularity
- Each bead should be completable in **under 750 lines of code**
- Tasks should be atomic enough for one agent to complete without coordination
- **The `dsl` and `assertions` work share the `it` macro body** — these must be one reservation unit or have an explicitly defined seam (e.g. the power transformer is a pure `NimNode -> NimNode` proc with a frozen signature exported from `src/bddy/transform.nim`)

---

## File Reservation Planning

```
# Setup:            bddy.nimble
# Core runner:      src/bddy/runner.nim   (TestResult, OutputFormatter base, registry, exit code)
# DSL macro:        src/bddy/dsl.nim      (spec, it, block dispatch, shared scope, also: semantics)
# Transform:        src/bddy/transform.nim (pure NimNode→NimNode power-assert transformer; seam between dsl and assertions tasks)
# Exception:        src/bddy/exceptions.nim (thrown/notThrown codegen, BddySkipError)
# Where macro:      src/bddy/where.nim    (pipe-table parsing, per-row codegen, name interpolation)
# Lifecycle:        src/bddy/lifecycle.nim (beforeAll/afterAll/beforeEach/afterEach, nested spec)
# Skip:             src/bddy/skip.nim     (skip(), xit)
# Console fmt:      src/bddy/formatters/console.nim
# JUnit fmt:        src/bddy/formatters/junit.nim
# TAP fmt:          src/bddy/formatters/tap.nim
# Public API:       src/bddy.nim          (re-exports all public symbols)
# Bootstrap tests:  tests/bootstrap/*.nim
# Self-hosted tests:tests/*.nim
# CI:               .github/workflows/ci.yml
```

---

## Completeness Checklist

Ensure your task graph includes:

- [ ] Nimble package setup (`.nimble`, `src/` layout, `tests/` dirs, `task test`, `task docs`)
- [ ] Core types: `TestStatus`, `AssertionCapture`, `TestResult` (with `durationSec`), `OutputFormatter` virtual method interface, formatter registry (`addOutputFormatter`/`delOutputFormatter`/`resetOutputFormatters`)
- [ ] Process exit code: non-zero on any `tsFailed`/`tsError` result (via `setProgramResult` or `quit`)
- [ ] DSL macro: `spec`/`it` parsing all block labels with correct arity dispatch (2-child vs 3-child `nnkCall`), shared single-scope codegen for all blocks in one `it`
- [ ] Power assertion transformer (`src/bddy/transform.nim`): pure `NimNode→NimNode`, handles infix comparisons with genSym LHS/RHS capture, skips short-circuit operators, skips declarations/assignments/discard/control-flow, special-cases `thrown`/`notThrown` before generic nnkCall handling, failure format matching `check` style
- [ ] `thrown(T)` / `notThrown(T)`: act-block try/except wrapping, unasserted exception = failure, no-act-block compile error, subtype matching via `of`, `thrown` returns `ref T`
- [ ] `verify:` / `assert:` blocks (aliases for combined act+then, cannot coexist with separate `act:`/`then:`)
- [ ] `also:` continuation (inherits preceding block's transform mode)
- [ ] `cleanup:` via try/finally; cleanup exceptions reported as separate test error
- [ ] `where:` data table macro: infix-flatten for multi-column, single-column code path, operator precedence error/warning, column-count mismatch error, header-only error, per-row block codegen with column lets, name interpolation (`#col`, `##` escape), row-indexed test names
- [ ] Lifecycle hooks: `beforeAll`/`afterAll`/`beforeEach`/`afterEach`, outermost-first/innermost-last ordering for nested `spec`
- [ ] Nested `spec` blocks (recursive macro; suite names concatenated for JUnit classname)
- [ ] Skip: `skip()` proc + `xit` alias; skipped count in formatters
- [ ] Console formatter: color + TTY detection, `-d:bddyColor`, `check`-style failure output, Windows `enableTrueColors()`
- [ ] JUnit XML formatter: buffered architecture, full counts, `classname`, `timestamp`, `time`, `<system-out>` with assertion captures, XML escaping, `-d:bddyJunit`
- [ ] TAP 13 formatter: buffered, plan line at `runEnded`, YAML diagnostics with `AssertionCapture` data, console formatter silenced to stdout when TAP active, `-d:bddyTap`
- [ ] JS backend guards: `when defined(js)` disables `std/terminal`, JUnit file I/O, TAP stdout conflict; console degrades to plain echo
- [ ] Bootstrap smoke layer (`tests/bootstrap/`): plain `doAssert` tests for `it` macro codegen, power-assert transformer, `where:` expansion — these are a dependency of the self-hosted suite
- [ ] Self-hosted test suite (`tests/`): exercises all DSL features; must pass as a gate
- [ ] README: usage examples, block vocabulary reference, `it`/sequtils shadowing note, `where:` precedence/parenthesization doc, coverage instrumentation commands, CI integration snippets (GitLab, GitHub Actions, CircleCI)
- [ ] CI: GitHub Actions workflow with Nim 2.0.0 + 2.2.x matrix, Linux + macOS + Windows runners (Windows tests the `enableTrueColors()` path and Win32 terminal API), JUnit XML uploaded as artifact and to `dorny/test-reporter`
- [ ] `.gitignore`: `nimcache/`, `*.gcda`, `*.gcno`, `*.gcov`, generated JUnit XML, compiled test binaries
