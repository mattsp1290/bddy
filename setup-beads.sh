#!/bin/bash
# Project: bddy
# Generated: 2026-06-04
# Spock-inspired BDD testing framework for Nim

set -e

if [ ! -d ".beads" ]; then
    bd init
fi

echo "Creating bddy task graph..."

# ========================================
# Phase 1: Setup & Infrastructure
# ========================================

SETUP_NIMBLE=$(bd create "Initialize Nimble package and repo layout" \
  -d "Create bddy.nimble: name='bddy', version='0.1.0', author='Matt Spurlin', description='Spock-inspired BDD testing framework for Nim', license='MIT', srcDir='src'. Add requires 'nim >= 2.0.0'. Create directories: src/bddy/, src/bddy/formatters/, tests/, tests/bootstrap/, examples/. Create src/bddy.nim stub (umbrella re-export). Add task test and task docs entries. Done when: nimble check passes and directory tree matches spec." \
  -p 0 -l setup --silent)

SETUP_GITIGNORE=$(bd create "Add .gitignore for Nim/CI build artifacts" \
  -d "File: .gitignore at repo root. Add: nimcache/, nimbledeps/, *.gcda, *.gcno, *.gcov, *.xml (generated JUnit), compiled test binaries (tests/bootstrap/test_*, tests/test_*), .DS_Store. Done when: file exists and covers all Nim/CI/OS detritus." \
  -p 1 -l setup --silent)
bd dep add $SETUP_GITIGNORE $SETUP_NIMBLE

SETUP_CONFIG=$(bd create "Add config.nims with Nim compiler flag documentation" \
  -d "File: config.nims in repo root. No mandatory flags needed (bddy is a pure stdlib macro library; users compile with normal Nim flags). Add a comment block documenting optional coverage flags: --debugger:native --passC:--coverage --passL:--coverage for gcov/lcov pipeline. Done when: file exists and nim c compiles a trivial Nim file without errors." \
  -p 2 -l setup --silent)
bd dep add $SETUP_CONFIG $SETUP_NIMBLE

# ========================================
# Phase 2: Core Types & Runner
# ========================================

CORE_TYPES=$(bd create "Implement core types: TestStatus, AssertionCapture, TestResult" \
  -d "File: src/bddy/runner.nim. Define: TestStatus = enum (tsOk, tsFailed, tsSkipped, tsError). AssertionCapture = object(source: string; value: string). TestResult = object(suiteName, testName, message, stackTrace: string; status: TestStatus; durationSec: float). All types exported. No logic, no dependencies. Done when: nim c src/bddy/runner.nim compiles clean with --mm:orc." \
  -p 0 -l core --silent)
bd dep add $CORE_TYPES $SETUP_NIMBLE

CORE_FORMATTER_IFACE=$(bd create "Implement OutputFormatter virtual interface and registry" \
  -d "File: src/bddy/runner.nim (extend). OutputFormatter = ref object of RootObj. Virtual methods (base procs): suiteStarted(f, suiteName: string), testStarted(f, testName: string), failureOccurred(f, checkpoints: seq[string], captures: seq[AssertionCapture], stackTrace: string), testEnded(f, result: TestResult), suiteEnded(f), runEnded(f). All {.base, gcsafe.}. Module-level formatter registry (thread-local seq[OutputFormatter]). Procs: addOutputFormatter, delOutputFormatter, resetOutputFormatters. Done when: compiles and basic add/remove/reset logic is exercised." \
  -p 0 -l core --silent)
bd dep add $CORE_FORMATTER_IFACE $CORE_TYPES

CORE_EXIT_CODE=$(bd create "Implement process exit code tracking in test runner" \
  -d "File: src/bddy/runner.nim (extend). Add module-level bool `bddyHadFailure`. Whenever a TestResult with status tsFailed or tsError is dispatched to formatters via testEnded, set bddyHadFailure = true. At program exit, call quit(1) if bddyHadFailure via addQuitProc. Export setProgramResult for test isolation. Must gate quit call on a compile-time flag so library users who embed bddy can disable it. Done when: a failed test causes exit code 1 in a compiled binary, a passing run exits 0." \
  -p 0 -l core --silent)
bd dep add $CORE_EXIT_CODE $CORE_FORMATTER_IFACE

# ========================================
# Phase 3: DSL Macro (spec/it + block dispatch)
# ========================================

DSL_SPEC_IT=$(bd create "Implement spec/it macros with block dispatch" \
  -d "File: src/bddy/dsl.nim. Implement: spec macro (3-child nnkCall: spec 'name': body). Iterates body stmtList, separates lifecycle hooks (beforeAll/afterAll/beforeEach/afterEach) from it/xit calls. it macro (3-child nnkCall: it 'name': body). Body is a stmtList of block-label calls. Each block label is a 2-child nnkCall (label: body). Parse block labels by node[0].strVal into: given, act, then, verify, assert, also, where, cleanup. Dispatch is arity-sensitive: 2-child for labels, 3-child for spec/it. Emit macros.error with lineInfo for unknown block labels. Done when: basic spec/it with given/then compiles and runs without macro errors." \
  -p 0 -l dsl --silent)
bd dep add $DSL_SPEC_IT $CORE_FORMATTER_IFACE

DSL_SHARED_SCOPE=$(bd create "Lower all it blocks into a single shared block scope" \
  -d "File: src/bddy/dsl.nim (extend). Codegen constraint: all blocks within one it (given, act, then, also, cleanup) must be lowered into a SINGLE shared block: scope so given: vars are visible in act: and then:. Strategy: collect all non-where block bodies in order, wrap them together in one block: statement. cleanup: block must be hoisted into a try/finally wrapper around the shared block. Done when: a variable declared in given: is accessible in then: at runtime without undeclared identifier error." \
  -p 0 -l dsl --silent)
bd dep add $DSL_SHARED_SCOPE $DSL_SPEC_IT

DSL_ALSO_SEMANTICS=$(bd create "Implement also: continuation block semantics" \
  -d "File: src/bddy/dsl.nim (extend). also: inherits the transformation mode of the most recently preceding non-also: block: also: after given: → plain setup (no assertion); also: after act: → plain action, wrapped in same try/except; also: after then:/verify: → power-asserted. Track previous block type during dispatch loop. Done when: an also: after then: power-asserts its expressions, an also: after given: does not assert." \
  -p 1 -l dsl --silent)
bd dep add $DSL_ALSO_SEMANTICS $DSL_SHARED_SCOPE

DSL_CLEANUP=$(bd create "Implement cleanup: block via try/finally" \
  -d "File: src/bddy/dsl.nim (extend). cleanup: wraps the shared block body in try/finally. The finally block runs the cleanup: body always, even on test failure. If cleanup: itself raises, catch it and report as a SEPARATE test error (set status tsError, dispatch to formatters) WITHOUT suppressing the original failure state. Done when: a failing test still runs cleanup: body; cleanup: exceptions are reported independently." \
  -p 1 -l dsl --silent)
bd dep add $DSL_CLEANUP $DSL_SHARED_SCOPE

# ========================================
# Phase 4: Power Assertion Transformer
# ========================================

TRANSFORM_CORE=$(bd create "Implement power-assert NimNode transformer" \
  -d "File: src/bddy/transform.nim. Export a pure proc transformThenBody(body: NimNode): NimNode that rewrites a then:/verify: stmtList for power assertions. Rules per top-level node kind: ASSERT (wrap in power check): nnkInfix (comparison ops ==,!=,<,<=,>,>=,in,notin,is,isnot), nnkCall/nnkCommand (general bool calls), nnkDotExpr (bool property), nnkPrefix (e.g. not x). SKIP (leave untouched): nnkVarSection, nnkLetSection, nnkConstSection, nnkAsgn, nnkDiscardStmt, nnkIfStmt, nnkCaseStmt, nnkForStmt, nnkWhileStmt, nnkBlockStmt, nnkCommentStmt. Use genSym for LHS/RHS capture on nnkInfix comparisons (evaluate once). Do NOT pre-evaluate and/or/not operands (preserve short-circuit). Special-case thrown/notThrown by callee ident BEFORE generic nnkCall handling. Guard each captured value print with 'when compiles(string($value))'. Done when: transformThenBody applied to a stmtList containing 'map.len == 1' emits LHS/RHS lets and an assertion with correct failure message." \
  -p 0 -l assertions --silent)
bd dep add $TRANSFORM_CORE $DSL_SPEC_IT

TRANSFORM_FAILURE_FORMAT=$(bd create "Implement power-assert failure output matching std/unittest check" \
  -d "File: src/bddy/transform.nim (extend). Failure output MUST match std/unittest check format exactly: header line 'test.nim(12, 9): Check failed: map.len == 1', then one '<sub-expr source> was <value>' line per non-literal captured sub-expression. Skip literal nodes (do not print '1 was 1' — that is noise). Use node.lineInfo for the location. Raise AssertionDefect (or a bddy subtype) to abort remaining then: statements for that test. Done when: a failing 'map.len == 1' test prints the exact two-line format shown in the spec." \
  -p 0 -l assertions --silent)
bd dep add $TRANSFORM_FAILURE_FORMAT $TRANSFORM_CORE

TRANSFORM_WIRE_DSL=$(bd create "Wire power-assert transformer into the it macro" \
  -d "File: src/bddy/dsl.nim + src/bddy/transform.nim. Call transformThenBody(body) on then: and verify:/assert: blocks inside the it macro before emitting the shared block scope. Ensure the frozen seam: transform.nim exports transformThenBody(body: NimNode): NimNode with a stable signature so dsl.nim and transform.nim can be developed as separate reservation units. Done when: a spec/it with a failing then: expression emits the power-assert failure message at runtime." \
  -p 0 -l assertions --silent)
bd dep add $TRANSFORM_WIRE_DSL $TRANSFORM_FAILURE_FORMAT
bd dep add $TRANSFORM_WIRE_DSL $DSL_SHARED_SCOPE

# ========================================
# Phase 5: thrown/notThrown + BddySkipError
# ========================================

EXCEPTIONS_THROWN=$(bd create "Implement thrown/notThrown codegen and BddySkipError" \
  -d "File: src/bddy/exceptions.nim. BddySkipError = object of CatchableError. In the it macro codegen for act:+then: structure: wrap act: body in try/except(CatchableError as e: bddyCaughtExc = e; Exception as e: bddyCaughtExc = e). In then: body, special-case callee ident 'notThrown': emit 'if bddyCaughtExc of T: fail(...)'; 'thrown': emit 'if bddyCaughtExc == nil: fail(\"expected T, nothing thrown\"); elif not(bddyCaughtExc of T): fail(...)'. thrown(T) must return the captured exception as ref T for 'let e = thrown(KeyError); e.msg == ...' usage. Subtype matching via Nim's 'of' operator. Unasserted exception (act: raised but no thrown/notThrown in then:) = test failure with 'Unexpected exception: Type: msg'. No act: block + thrown()/notThrown() = macros.error at compile time. Done when: all thrown/notThrown scenarios pass runtime tests." \
  -p 0 -l assertions --silent)
bd dep add $EXCEPTIONS_THROWN $TRANSFORM_WIRE_DSL

# ========================================
# Phase 6: verify: / assert: blocks
# ========================================

DSL_VERIFY=$(bd create "Implement verify:/assert: combined act+then blocks" \
  -d "File: src/bddy/dsl.nim (extend). verify: and assert: are aliases: combined act+then shorthand for pure functions. Both wrap their body in try/except (for thrown/notThrown support) AND power-assert expression-statements. The it macro recognizes both by node[0].strVal in [\"verify\", \"assert\"]. Cannot coexist with a separate act: or then: block in the same it — emit macros.error if combined. Done when: 'verify: x == 1' works identically to 'act: discard; then: x == 1' in terms of power-assert output." \
  -p 1 -l assertions --silent)
bd dep add $DSL_VERIFY $EXCEPTIONS_THROWN

# ========================================
# Phase 7: where: data table macro
# ========================================

WHERE_PARSER=$(bd create "Implement where: pipe-table row parsing" \
  -d "File: src/bddy/where.nim. Parse the where: stmtList as rows of pipe-separated values. Each row is left-associative nnkInfix('|',...) chain: flatten recursively to extract cells. Single-column row (no | infix): bare nnkIdent or literal — handle as separate code path from infix-flatten path. Header row is row[0], data rows are row[1..]. Error cases: header-only (zero data rows) → macros.error 'where: table has no data rows'; column-count mismatch → macros.error at that row's lineInfo 'where: row has N columns, expected M'; cell-level nnkInfix with operator other than | at top level without parens → warning/error with lineInfo (operator precedence constraint). Done when: a 2-column where: table with 3 data rows parses to correct header and cell values." \
  -p 0 -l feature-where --silent)
bd dep add $WHERE_PARSER $DSL_SHARED_SCOPE

WHERE_CODEGEN=$(bd create "Implement where: per-row block codegen and test name interpolation" \
  -d "File: src/bddy/where.nim (extend). For each data row generate: block: { let colA = row[0]; let colB = row[1]; ... then splice given:/act:/then: bodies with column idents in scope }. Mixed-type columns: each row is an independent block: with its own let bindings (no cross-row type unification). Append [0], [1], ... to test name always (not only on collision) for unique JUnit testcase names. Name interpolation: 'it \"max(#a,#b)==#c\":' — match #<ident> greedily (longest column name wins), escape ## → literal #, unknown column names → compile-time warning. Done when: a where: table with 3 data rows generates 3 separate test runs each with correct variable bindings." \
  -p 0 -l feature-where --silent)
bd dep add $WHERE_CODEGEN $WHERE_PARSER

# ========================================
# Phase 8: Lifecycle Hooks
# ========================================

LIFECYCLE_HOOKS=$(bd create "Implement beforeAll/afterAll/beforeEach/afterEach hooks" \
  -d "File: src/bddy/lifecycle.nim. In the spec macro: collect lifecycle hook calls from the body stmtList (identified by strVal in [beforeAll, afterAll, beforeEach, afterEach]). Separate them from it/xit calls. Codegen: beforeAll body → runs once before all it blocks in this spec (wrapped in a block before the it loop); afterAll body → runs once after all its (wrapped in defer or try/finally AFTER it loop, always runs even on failure); beforeEach body → inlined at the start of each generated it block; afterEach body → inlined at the end of each it block (via defer or try/finally, always runs). Done when: beforeEach/afterEach run for each test; beforeAll/afterAll run exactly once per spec." \
  -p 1 -l feature-lifecycle --silent)
bd dep add $LIFECYCLE_HOOKS $DSL_SPEC_IT

LIFECYCLE_NESTED=$(bd create "Implement nested spec hook ordering (outermost-first)" \
  -d "File: src/bddy/lifecycle.nim (extend). Nested spec support: spec macro must handle recursive nesting. Hook ordering: beforeAll/beforeEach run outermost-first; afterAll/afterEach run innermost-first (matches RSpec/Jasmine). beforeAll at each nesting level runs once per level (not once globally). Suite names are concatenated for JUnit classname (outer: 'Outer > Inner'). Done when: a two-level nested spec has hooks fire in the correct outermost-first/innermost-last order verified by a test that records hook call order." \
  -p 2 -l feature-lifecycle --silent)
bd dep add $LIFECYCLE_NESTED $LIFECYCLE_HOOKS

# ========================================
# Phase 9: Skip Mechanism
# ========================================

FEATURE_SKIP=$(bd create "Implement skip() proc and xit alias" \
  -d "File: src/bddy/skip.nim. skip() is a proc that raises BddySkipError (defined in exceptions.nim). The it runner catches BddySkipError and sets test status to tsSkipped; body after skip() is not executed. xit 'name': body is a macro alias that emits skip() as the first statement of the body before the remaining user code. Skipped tests are reported to formatters (testEnded with tsSkipped) and counted in the skipped tally. Done when: an xit test is reported as skipped (not failed/error) and skipped count is correct in output." \
  -p 1 -l feature-skip --silent)
bd dep add $FEATURE_SKIP $EXCEPTIONS_THROWN

# ========================================
# Phase 10: Console Formatter
# ========================================

FMT_CONSOLE=$(bd create "Implement console formatter with ANSI color and TTY detection" \
  -d "File: src/bddy/formatters/console.nim. ConsoleFormatter = ref object of OutputFormatter(colored: bool). Color gated on isatty(stdout) checked once at init; stored as colored field. Override via -d:bddyColor:auto|on|off (compile-time string define). On Windows call enableTrueColors() at startup for 24-bit color. Use styledWriteLine/styledEcho from std/terminal. Failure format MUST match std/unittest check style: '<file>(<line>, <col>): Check failed: <expr>' then '<sub-expr> was <value>' lines. Green for pass, red for fail, yellow for skip, cyan for suite names. Degrade gracefully when defined(js): plain echo, no std/terminal import (guard with when). Done when: passing tests print green, failing tests print the exact check-style failure lines." \
  -p 0 -l output --silent)
bd dep add $FMT_CONSOLE $CORE_FORMATTER_IFACE

# ========================================
# Phase 11: JUnit XML Formatter
# ========================================

FMT_JUNIT=$(bd create "Implement JUnit XML formatter (buffered architecture)" \
  -d "File: src/bddy/formatters/junit.nim. JUnitFormatter = ref object of OutputFormatter. Architecture: BUFFERED — buffer all TestResult objects per suite in memory; write <testsuite> open tag with correct counts only at suiteEnded. Write </testsuites> at runEnded. XML structure: <?xml version='1.0' encoding='UTF-8'?><testsuites tests=N failures=N errors=N skipped=N time=S><testsuite name classname tests failures errors skipped time timestamp=ISO8601><testcase name classname time><skipped/>|<failure>|<error>|<system-out> with assertion captures</testcase></testsuite></testsuites>. Required: classname on both testsuite and testcase (suite name for both), timestamp ISO-8601 UTC on testsuite, time in seconds 5 decimal places on testcase/testsuite/testsuites. XML-escape <>&\"' in all text and attribute values. Activated via -d:bddyJunit:/path/to/output.xml (opens file at startup, closes at runEnded). Also programmable via newJUnitFormatter(stream). Disable with when defined(js) guard + compile warning. Done when: a JUnit XML file is written and passes xmllint; GitLab CI can parse it." \
  -p 0 -l output --silent)
bd dep add $FMT_JUNIT $CORE_FORMATTER_IFACE

# ========================================
# Phase 12: TAP 13 Formatter
# ========================================

FMT_TAP=$(bd create "Implement TAP 13 formatter (buffered, plan-line at runEnded)" \
  -d "File: src/bddy/formatters/tap.nim. TapFormatter = ref object of OutputFormatter. Architecture: BUFFERED — TAP plan line '1..N' requires total count up front. Buffer all results; emit full TAP output at runEnded to stdout. Format: 'TAP version 13', '1..N', 'ok N - suite: test [0]', 'not ok N - suite: test [1]', YAML diagnostic block for failures (message, severity, data with AssertionCapture key:value pairs), 'ok N - suite: skipped test # SKIP reason'. Console formatter MUST be silenced/redirected to stderr when TAP is active (they conflict on stdout). Activated via -d:bddyTap. Done when: a test run with -d:bddyTap emits valid TAP 13 output parseable by a TAP harness; plan line count matches actual test count." \
  -p 1 -l output --silent)
bd dep add $FMT_TAP $CORE_FORMATTER_IFACE

# ========================================
# Phase 13: Public API Umbrella
# ========================================

API_UMBRELLA=$(bd create "Implement src/bddy.nim public API umbrella re-export" \
  -d "File: src/bddy.nim. Re-export all public symbols from: runner.nim (TestResult, TestStatus, AssertionCapture, OutputFormatter, add/del/resetOutputFormatter), dsl.nim (spec, it, xit), exceptions.nim (thrown, notThrown, BddySkipError), skip.nim (skip), where.nim (where: codegen wired through dsl.nim), lifecycle.nim (hooks wired through spec macro), formatters/console.nim (ConsoleFormatter, newConsoleFormatter), formatters/junit.nim (JUnitFormatter, newJUnitFormatter), formatters/tap.nim (TapFormatter, newTapFormatter). At module init: register ConsoleFormatter by default (unless -d:bddyTap is set, which silences console to stderr). Wire -d:bddyJunit and -d:bddyTap defines here. Done when: 'import bddy' gives access to all DSL symbols and a test compiles end-to-end." \
  -p 0 -l core --silent)
bd dep add $API_UMBRELLA $FMT_CONSOLE
bd dep add $API_UMBRELLA $FMT_JUNIT
bd dep add $API_UMBRELLA $FMT_TAP
bd dep add $API_UMBRELLA $FEATURE_SKIP
bd dep add $API_UMBRELLA $DSL_VERIFY
bd dep add $API_UMBRELLA $WHERE_CODEGEN
bd dep add $API_UMBRELLA $LIFECYCLE_HOOKS
bd dep add $API_UMBRELLA $DSL_CLEANUP
bd dep add $API_UMBRELLA $DSL_ALSO_SEMANTICS

# ========================================
# Phase 14: Bootstrap Smoke Layer
# ========================================

TEST_BOOTSTRAP_MACRO=$(bd create "Write bootstrap tests for it macro and block dispatch" \
  -d "File: tests/bootstrap/test_macro_codegen.nim. Use plain doAssert and std/unittest (NOT bddy — bootstrap layer cannot depend on bddy being correct). Test via macro expansion: (1) a basic spec/it with given/act/then generates shared scope code; (2) variables declared in given: are accessible in then: (compile test); (3) also: after then: is power-asserted; (4) also: after given: is not; (5) cleanup: body runs even when then: fails; (6) verify:/assert: blocks compile; (7) xit compiles and marks test skipped. These are compile-time + doAssert runtime checks. Done when: nim c -r tests/bootstrap/test_macro_codegen.nim exits 0." \
  -p 0 -l testing --silent)
bd dep add $TEST_BOOTSTRAP_MACRO $API_UMBRELLA

TEST_BOOTSTRAP_POWER=$(bd create "Write bootstrap tests for power-assert transformer" \
  -d "File: tests/bootstrap/test_power_assert.nim. Test transformThenBody directly with macros.dumpTree / macro output inspection (use a test macro that calls transformThenBody and checks the returned NimNode tree shape). Verify: (1) map.len == 1 produces two genSym lets (LHS and RHS) and an assert call; (2) x != nil and x.f == 1 does NOT produce lets for x and x.f (short-circuit operators skipped); (3) var declarations are passed through untouched; (4) discard statements are passed through; (5) thrown/notThrown are special-cased before generic nnkCall handling; (6) failure message format is 'Check failed: <expr>' with 'was' lines. Done when: nim c -r tests/bootstrap/test_power_assert.nim exits 0." \
  -p 0 -l testing --silent)
bd dep add $TEST_BOOTSTRAP_POWER $API_UMBRELLA

TEST_BOOTSTRAP_WHERE=$(bd create "Write bootstrap tests for where: table macro expansion" \
  -d "File: tests/bootstrap/test_where_expansion.nim. Test where: macro codegen: (1) a 2-column table with 3 data rows generates 3 independent block: scopes; (2) test names are appended with [0],[1],[2]; (3) column idents are in scope inside each block; (4) column-count mismatch emits macros.error (test by wrapping in a 'when false' or using staticAssert trick — or document as compile-error test); (5) header-only table emits macros.error; (6) name interpolation 'max(#a,#b)==#c' substitutes correctly; (7) ## escapes to literal #. Done when: nim c -r tests/bootstrap/test_where_expansion.nim exits 0." \
  -p 0 -l testing --silent)
bd dep add $TEST_BOOTSTRAP_WHERE $API_UMBRELLA

# ========================================
# Phase 15: Self-Hosted Test Suite
# ========================================

TEST_SELF_CORE=$(bd create "Write self-hosted bddy tests for core DSL features" \
  -d "File: tests/test_core.nim. Written entirely in bddy syntax. Cover: (1) basic given/act/then with passing assertions; (2) failing then: emits correct power-assert message (capture stderr output and pattern-match); (3) thrown(KeyError) catches the right exception type and returns ref T; (4) notThrown(KeyError) passes when no exception; (5) unasserted exception fails the test with 'Unexpected exception:' message; (6) verify:/assert: blocks work for pure functions; (7) cleanup: runs after failure; (8) also: after then: is power-asserted; (9) also: after given: is plain setup. Depends on bootstrap smoke layer passing first. Done when: nim c -r tests/test_core.nim exits 0 with all tests passing." \
  -p 0 -l testing --silent)
bd dep add $TEST_SELF_CORE $TEST_BOOTSTRAP_MACRO
bd dep add $TEST_SELF_CORE $TEST_BOOTSTRAP_POWER

TEST_SELF_WHERE=$(bd create "Write self-hosted bddy tests for where: data tables" \
  -d "File: tests/test_where.nim. Written in bddy syntax. Cover: (1) multi-column where: table with 3+ rows; (2) single-column where: table; (3) name interpolation in test names; (4) ## escape in test names; (5) mixed numeric types across rows (each row independent block); (6) row-indexed test names [0],[1],... appear in formatter output; (7) where: combined with lifecycle hooks (beforeEach runs for each row). Done when: nim c -r tests/test_where.nim exits 0." \
  -p 1 -l testing --silent)
bd dep add $TEST_SELF_WHERE $TEST_SELF_CORE
bd dep add $TEST_SELF_WHERE $TEST_BOOTSTRAP_WHERE

TEST_SELF_LIFECYCLE=$(bd create "Write self-hosted bddy tests for lifecycle hooks" \
  -d "File: tests/test_lifecycle.nim. Written in bddy syntax. Cover: (1) beforeEach runs before each it; (2) afterEach runs after each it even on failure; (3) beforeAll runs once per spec; (4) afterAll runs once after all its; (5) nested spec: outer beforeEach runs before inner beforeEach; (6) nested spec: inner afterEach runs before outer afterEach; (7) hook execution order is verified by appending to a shared seq[string] and asserting the sequence. Done when: nim c -r tests/test_lifecycle.nim exits 0." \
  -p 1 -l testing --silent)
bd dep add $TEST_SELF_LIFECYCLE $TEST_SELF_CORE
bd dep add $TEST_SELF_LIFECYCLE $LIFECYCLE_NESTED

TEST_SELF_OUTPUT=$(bd create "Write self-hosted bddy tests for output formatters" \
  -d "File: tests/test_output.nim. Written in bddy syntax. Cover: (1) JUnit XML is written when -d:bddyJunit=output.xml and contains correct structure (parse with std/xmlparser or string matching); (2) TAP output when -d:bddyTap contains '1..N' plan line and correct ok/not ok lines; (3) ConsoleFormatter emits failure lines matching check style; (4) skipped tests appear in JUnit with <skipped/> element; (5) process exits with code 1 when any test fails (fork a subprocess with a failing test and check exit code). Done when: nim c -r tests/test_output.nim exits 0." \
  -p 1 -l testing --silent)
bd dep add $TEST_SELF_OUTPUT $TEST_SELF_CORE
bd dep add $TEST_SELF_OUTPUT $CORE_EXIT_CODE

TEST_SELF_SKIP=$(bd create "Write self-hosted bddy tests for skip and xit" \
  -d "File: tests/test_skip.nim. Written in bddy syntax. Cover: (1) skip() marks test skipped and body after skip() does not run (use a side-effecting proc to verify); (2) xit 'name': marks test skipped immediately; (3) skipped tests counted correctly in formatter summary; (4) skipped tests do NOT cause exit code 1; (5) skip reason is passed to formatters. Done when: nim c -r tests/test_skip.nim exits 0 with correct skip counts reported." \
  -p 1 -l testing --silent)
bd dep add $TEST_SELF_SKIP $TEST_SELF_CORE
bd dep add $TEST_SELF_SKIP $FEATURE_SKIP

# ========================================
# Phase 16: Documentation
# ========================================

DOCS_README=$(bd create "Write README with full usage guide and CI integration docs" \
  -d "File: README.md. Include: (1) Installation (nimble install) and basic import; (2) Complete block vocabulary reference table (given/act/then/verify/assert/also/cleanup/where/spec/it/xit) with one-line descriptions; (3) it/sequtils shadowing note — mapIt/filterIt etc work correctly inside test bodies because sequtils it wins lexically inside those calls; (4) where: precedence/parenthesization doc — cells with operators < | precedence MUST be parenthesized, with example; (5) thrown/notThrown usage examples; (6) Code coverage instrumentation: --debugger:native --passC:--coverage --passL:--coverage then gcov/lcov pipeline per hookrace.net/blog/nim-code-coverage/; (7) CI integration snippets for GitHub Actions (dorny/test-reporter), GitLab CI (artifacts:reports:junit), CircleCI (store_test_results); (8) -d:bddyColor, -d:bddyJunit, -d:bddyTap defines documented. Done when: README is complete and examples compile." \
  -p 2 -l docs --silent)
bd dep add $DOCS_README $API_UMBRELLA

DOCS_EXAMPLES=$(bd create "Write example files demonstrating bddy DSL features" \
  -d "Directory: examples/. Create: examples/basic.nim (spec/it/given/act/then, thrown/notThrown), examples/data_driven.nim (where: table with name interpolation), examples/lifecycle.nim (beforeEach/afterEach/beforeAll/afterAll), examples/pure_functions.nim (verify:/assert: for pure function testing). Each file must compile and run with 'nim c -r'. Examples serve as README code samples and integration test corpus. Done when: all example files compile clean with nim 2.0.0." \
  -p 2 -l docs --silent)
bd dep add $DOCS_EXAMPLES $API_UMBRELLA

# ========================================
# Phase 17: CI & Deploy
# ========================================

CI_GITHUB=$(bd create "Configure GitHub Actions CI matrix workflow" \
  -d "File: .github/workflows/ci.yml. Steps: (1) checkout; (2) install Nim via choosenim with matrix: [2.0.0, stable] (covers min version and current); (3) run 'nimble test' which runs bootstrap layer then self-hosted suite; (4) upload JUnit XML as artifact (uses -d:bddyJunit=test-results.xml); (5) use dorny/test-reporter action to display results in PR checks. Matrix: runs-on: [ubuntu-latest, macos-latest, windows-latest] (Windows tests the enableTrueColors() path). On Windows: test the terminal API path. On all platforms: verify exit code behavior. Done when: a push to main triggers the workflow and all matrix jobs pass." \
  -p 1 -l deploy --silent)
bd dep add $CI_GITHUB $TEST_SELF_OUTPUT
bd dep add $CI_GITHUB $TEST_SELF_WHERE
bd dep add $CI_GITHUB $TEST_SELF_LIFECYCLE
bd dep add $CI_GITHUB $TEST_SELF_SKIP

NIMBLE_TASKS=$(bd create "Add nimble task test and task docs to bddy.nimble" \
  -d "File: bddy.nimble (extend). Add 'task test' that: (1) compiles and runs bootstrap smoke layer (all files in tests/bootstrap/); (2) compiles and runs self-hosted test suite (all files in tests/ excluding tests/bootstrap/); fails fast on first layer failure so bootstrap must pass before self-hosted. Add 'task docs' that runs 'nim doc --project --index:on src/bddy.nim' to generate HTML docs. Add 'task examples' that compiles all files in examples/. Done when: 'nimble test' runs both layers in order and 'nimble docs' generates HTML documentation." \
  -p 1 -l deploy --silent)
bd dep add $NIMBLE_TASKS $TEST_SELF_OUTPUT
bd dep add $NIMBLE_TASKS $DOCS_EXAMPLES

echo ""
echo "====================================="
echo "bddy task graph created!"
echo "====================================="
echo ""
echo "View your task graph:"
echo "  bd ready              # List unblocked tasks (ready to start)"
echo "  bd list               # List all beads"
echo "  bd graph              # Show dependency graph"
echo ""
echo "Phases:"
echo "  setup         - Nimble package, .gitignore, config"
echo "  core          - Runner, types, formatter interface, exit code, public API"
echo "  dsl           - spec/it macro, block dispatch, shared scope, also:, cleanup:"
echo "  assertions    - Power assert transformer, thrown/notThrown, verify:/assert:"
echo "  feature-where - where: data table macro"
echo "  feature-lifecycle - beforeAll/afterAll/beforeEach/afterEach, nested spec"
echo "  feature-skip  - skip() and xit"
echo "  output        - Console, JUnit XML, TAP 13 formatters"
echo "  testing       - Bootstrap smoke layer + self-hosted test suite"
echo "  docs          - README, examples"
echo "  deploy        - GitHub Actions CI, nimble tasks"
