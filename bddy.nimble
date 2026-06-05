# Package

version       = "0.1.0"
author        = "Matt Spurlin"
description   = "Spock-inspired BDD testing framework for Nim"
license       = "MIT"
srcDir        = "src"

# Dependencies

requires "nim >= 2.0.0"

const exampleFiles = [
  "examples/basic.nim",
  "examples/data_driven.nim",
  "examples/lifecycle.nim",
  "examples/pure_functions.nim",
]

# Tasks

task test, "Run the test suite":
  const exeSuffix = when defined(windows): ".exe" else: ""

  # Bootstrap smoke test — compiles and runs in one step.
  exec "nim c -r tests/bootstrap/test_bootstrap.nim"

  # Bootstrap macro codegen tests — it/xit/block dispatch (bddy-85d).
  exec "nim c -r tests/bootstrap/test_macro_codegen.nim"

  # Exit-code contract tests — compile first, then run and check exit codes manually.
  # exec would abort on non-zero; gorgeEx lets us assert the exit code is what we expect.
  exec "nim c --outdir:tests/exitcode tests/exitcode/test_exitfail.nim"
  let (failOut, failCode) = gorgeEx("tests/exitcode/test_exitfail" & exeSuffix)
  if failCode != 1:
    echo "FAIL: test_exitfail exited " & $failCode & " (expected 1)"
    if failOut.len > 0: echo failOut
    quit(1)

  exec "nim c --outdir:tests/exitcode tests/exitcode/test_exitpass.nim"
  let (passOut, passCode) = gorgeEx("tests/exitcode/test_exitpass" & exeSuffix)
  if passCode != 0:
    echo "FAIL: test_exitpass exited " & $passCode & " (expected 0)"
    if passOut.len > 0: echo passOut
    quit(1)

  exec "nim c --outdir:tests/exitcode tests/exitcode/test_exiterror.nim"
  let (errorOut, errorCode) = gorgeEx("tests/exitcode/test_exiterror" & exeSuffix)
  if errorCode != 1:
    echo "FAIL: test_exiterror exited " & $errorCode & " (expected 1)"
    if errorOut.len > 0: echo errorOut
    quit(1)

  # Conductor dispatch tests.
  exec "nim c -r tests/conductor/test_conductor.nim"

  # Power-assert transformer tests.
  exec "nim c -r tests/transform/test_transform.nim"

  # Power-assert failure format tests (bddy-dj2).
  exec "nim c -r tests/transform_dj2/test_transform_dj2.nim"

  # Power-assert transformer structural (bootstrap) tests.
  exec "nim c -r tests/bootstrap/test_power_assert.nim"

  # Console formatter tests (bddy-gff).
  exec "nim c -r tests/console/test_console.nim"

  # JUnit XML formatter tests (bddy-284).
  exec "nim c -r tests/junit/test_junit.nim"

  # where: pipe-table parser tests (bddy-xj3).
  exec "nim c -r tests/where/test_where.nim"
  let (noDataOut, noDataCode) = gorgeEx("nim c --outdir:tests/where tests/where/test_where_no_data.nim")
  if noDataCode == 0:
    echo "FAIL: test_where_no_data compiled (expected compile error)"
    quit(1)
  if noDataOut.find("where: table has no data rows") < 0:
    echo "FAIL: test_where_no_data missing expected error message"
    echo noDataOut
    quit(1)
  let (mismatchOut, mismatchCode) = gorgeEx("nim c --outdir:tests/where tests/where/test_where_mismatch.nim")
  if mismatchCode == 0:
    echo "FAIL: test_where_mismatch compiled (expected compile error)"
    quit(1)
  if mismatchOut.find("columns, expected") < 0:
    echo "FAIL: test_where_mismatch missing expected error message"
    echo mismatchOut
    quit(1)
  let (ambigOut, ambigCode) = gorgeEx("nim c --outdir:tests/where tests/where/test_where_ambiguous_cell.nim")
  if ambigCode == 0:
    echo "FAIL: test_where_ambiguous_cell compiled (expected compile error)"
    quit(1)
  if ambigOut.find("non-pipe infix operator") < 0:
    echo "FAIL: test_where_ambiguous_cell missing expected error message"
    echo ambigOut
    quit(1)

  # where: per-row codegen tests (bddy-8ww): parametrization, name interpolation, mixed types.
  exec "nim c -r tests/where/test_where_codegen.nim"
  # where: + cleanup: and where: + act:/thrown() regression tests (bddy-8ww review).
  exec "nim c -r tests/where/test_where_combo.nim"
  let (unknownColOut, unknownColCode) = gorgeEx(
    "nim c --outdir:tests/where tests/where/test_where_codegen_unknown_col.nim")
  if unknownColCode != 0:
    echo "FAIL: test_where_codegen_unknown_col should compile (only warns), got exit " & $unknownColCode
    echo unknownColOut
    quit(1)
  if unknownColOut.find("unknown column") < 0:
    echo "FAIL: test_where_codegen_unknown_col missing expected warning"
    echo unknownColOut
    quit(1)

  # where: table macro expansion bootstrap tests (bddy-ttz).
  exec "nim c -r tests/bootstrap/test_where_expansion.nim"

  # DSL spec/it macro acceptance tests (bddy-4f6).
  exec "nim c -r tests/dsl/test_dsl.nim"

  # skip() proc and xit macro tests (bddy-klb).
  exec "nim c -r tests/skip/test_skip.nim"

  # verify:/assert: combined act+then tests (bddy-70m).
  exec "nim c -r tests/verify/test_verify.nim"
  exec "nim c --outdir:tests/verify tests/verify/test_verify_fail.nim"
  let (verifyFailOut, verifyFailCode) = gorgeEx("tests/verify/test_verify_fail" & exeSuffix)
  if verifyFailCode != 1:
    echo "FAIL: test_verify_fail should exit 1, got " & $verifyFailCode
    if verifyFailOut.len > 0: echo verifyFailOut
    quit(1)
  if verifyFailOut.find("verify fail path assertions passed") < 0:
    echo "FAIL: test_verify_fail assertions not reached"
    echo verifyFailOut
    quit(1)
  let (verifyConflictOut, verifyConflictCode) = gorgeEx(
    "nim c --outdir:tests/verify tests/verify/test_verify_conflict.nim")
  if verifyConflictCode == 0:
    echo "FAIL: test_verify_conflict compiled (expected compile error)"
    quit(1)
  if verifyConflictOut.find("cannot coexist with act:") < 0:
    echo "FAIL: test_verify_conflict missing expected error"
    echo verifyConflictOut
    quit(1)
  # Compile-error check: thrown() inside verify: must be rejected at compile time.
  let (verifyThrownOut, verifyThrownCode) = gorgeEx(
    "nim c --outdir:tests/verify tests/verify/test_verify_thrown.nim")
  if verifyThrownCode == 0:
    echo "FAIL: test_verify_thrown compiled (expected compile error)"
    quit(1)
  if verifyThrownOut.find("cannot be used inside verify:/assert:") < 0:
    echo "FAIL: test_verify_thrown missing expected error"
    echo verifyThrownOut
    quit(1)

  # also: continuation block semantics (bddy-r1q).
  exec "nim c -r tests/also/test_also.nim"
  exec "nim c --outdir:tests/also tests/also/test_also_fail.nim"
  let (alsoFailOut, alsoFailCode) = gorgeEx("tests/also/test_also_fail" & exeSuffix)
  if alsoFailCode != 1:
    echo "FAIL: test_also_fail should exit 1, got " & $alsoFailCode
    if alsoFailOut.len > 0: echo alsoFailOut
    quit(1)
  if alsoFailOut.find("also: fail path assertions passed") < 0:
    echo "FAIL: test_also_fail assertions not reached"
    echo alsoFailOut
    quit(1)
  # Compile-error check: thrown() in also: after verify: must be rejected at compile time.
  let (alsoVerifyThrownOut, alsoVerifyThrownCode) = gorgeEx(
    "nim c --outdir:tests/also tests/also/test_also_verify_thrown.nim")
  if alsoVerifyThrownCode == 0:
    echo "FAIL: test_also_verify_thrown compiled (expected compile error)"
    quit(1)
  if alsoVerifyThrownOut.find("cannot be used in also: after verify:/assert:") < 0:
    echo "FAIL: test_also_verify_thrown missing expected error"
    echo alsoVerifyThrownOut
    quit(1)

  # Lifecycle hook tests: beforeAll/afterAll/beforeEach/afterEach (bddy-07i).
  exec "nim c -r tests/lifecycle/test_lifecycle.nim"
  # Verify afterAll/afterEach run even when a test fails (exits 1 intentionally).
  exec "nim c --outdir:tests/lifecycle tests/lifecycle/test_lifecycle_fail.nim"
  let (lifecycleFailOut, lifecycleFailCode) = gorgeEx("tests/lifecycle/test_lifecycle_fail" & exeSuffix)
  if lifecycleFailCode != 1:
    echo "FAIL: test_lifecycle_fail should exit 1, got " & $lifecycleFailCode
    if lifecycleFailOut.len > 0: echo lifecycleFailOut
    quit(1)
  if lifecycleFailOut.find("afterAll ran") < 0:
    echo "FAIL: afterAll did not run on test failure"
    echo lifecycleFailOut
    quit(1)
  if lifecycleFailOut.find("afterEach count: 2") < 0:
    echo "FAIL: afterEach count wrong on test failure (expected 2)"
    echo lifecycleFailOut
    quit(1)

  # TAP 13 formatter unit tests (bddy-esc).
  exec "nim c -r tests/tap/test_tap.nim"

  # TAP 13 formatter integration test: -d:bddyTap auto-registration, plan==count (bddy-esc).
  exec "nim c -d:bddyTap --outdir:tests/tap tests/tap/tap_fixture.nim"
  let (tapOut, tapCode) = gorgeEx("tests/tap/tap_fixture" & exeSuffix)
  if tapCode != 1:
    echo "FAIL: tap_fixture exited " & $tapCode & " (expected 1 for failing test)"
    if tapOut.len > 0: echo tapOut
    quit(1)
  if tapOut.find("TAP version 13") < 0:
    echo "FAIL: tap_fixture missing TAP version 13 header"
    echo tapOut
    quit(1)
  if tapOut.find("1..2") < 0:
    echo "FAIL: tap_fixture plan line missing or wrong (expected 1..2)"
    echo tapOut
    quit(1)
  if tapOut.find("ok 1 - ") < 0:
    echo "FAIL: tap_fixture missing ok 1 passing test line"
    echo tapOut
    quit(1)
  if tapOut.find("not ok 2 - ") < 0:
    echo "FAIL: tap_fixture missing not ok 2 failing test line"
    echo tapOut
    quit(1)
  # Verify plan N matches actual test-line count
  var tapLineCount = 0
  for line in tapOut.splitLines():
    if line.startsWith("ok ") or line.startsWith("not ok "):
      tapLineCount += 1
  if tapLineCount != 2:
    echo "FAIL: tap_fixture plan says 1..2 but counted " & $tapLineCount & " test lines"
    echo tapOut
    quit(1)

  # DSL error-mode tests: unconsumed act exception → tsError, failing assertion → tsFailed.
  # Binary records failures and exits 1 — verified here via gorgeEx.
  exec "nim c --outdir:tests/dsl tests/dsl/test_dsl_err.nim"
  let (dslErrOut, dslErrCode) = gorgeEx("tests/dsl/test_dsl_err" & exeSuffix)
  if dslErrCode != 1:
    echo "FAIL: test_dsl_err exited " & $dslErrCode & " (expected 1)"
    if dslErrOut.len > 0: echo dslErrOut
    quit(1)

  # DSL cleanup raising-exception regression tests (bddy-3zm fix-review).
  # Covers: single-dispatch guarantee and test-failure-wins semantics. Exits 1.
  exec "nim c --outdir:tests/dsl tests/dsl/test_dsl_cleanup.nim"
  let (cleanupOut, cleanupCode) = gorgeEx("tests/dsl/test_dsl_cleanup" & exeSuffix)
  if cleanupCode != 1:
    echo "FAIL: test_dsl_cleanup exited " & $cleanupCode & " (expected 1)"
    if cleanupOut.len > 0: echo cleanupOut
    quit(1)

  # Compile-failure test: thrown()/notThrown() without act: must be a compile error (bddy-5iz).
  let (noActOut, noActCode) = gorgeEx("nim c --outdir:tests/dsl tests/dsl/test_dsl_no_act_thrown.nim")
  if noActCode == 0:
    echo "FAIL: test_dsl_no_act_thrown compiled successfully (expected compile error)"
    quit(1)
  if noActOut.find("thrown()/notThrown() require an act: block") < 0:
    echo "FAIL: test_dsl_no_act_thrown did not emit the expected error message"
    echo noActOut
    quit(1)

  # notThrown() without act: must also be a compile error.
  let (noActOut2, noActCode2) = gorgeEx("nim c --outdir:tests/dsl tests/dsl/test_dsl_no_act_not_thrown.nim")
  if noActCode2 == 0:
    echo "FAIL: test_dsl_no_act_not_thrown compiled successfully (expected compile error)"
    quit(1)
  if noActOut2.find("thrown()/notThrown() require an act: block") < 0:
    echo "FAIL: test_dsl_no_act_not_thrown did not emit the expected error message"
    echo noActOut2
    quit(1)

  # Self-hosted core DSL tests (bddy-4du). Failure scenarios (2, 5, 7) are
  # tested via compile-time gorgeEx in test_core.nim itself — see that file's
  # header for the full scenario map. Fixtures compile on demand from gorgeEx.
  exec "nim c -r tests/test_core.nim"

  # Self-hosted skip/xit tests (bddy-flo).
  exec "nim c -r tests/test_skip.nim"

  # Self-hosted output formatter tests (bddy-g53). Fixtures are compiled
  # on demand via gorgeEx in test_output.nim itself.
  exec "nim c -r tests/test_output.nim"

  # Self-hosted where: data table tests (bddy-5lu). Covers 7 scenarios:
  # multi-column table, single-column, name interpolation, ## escape,
  # mixed numeric types, [N] row index suffixes, beforeEach per row.
  exec "nim c -r tests/test_where.nim"

  # Nested spec hook ordering tests (bddy-d7j). Verifies outermost-first /
  # innermost-last hook ordering and "Outer > Inner" suite name concatenation.
  exec "nim c -r tests/lifecycle/test_lifecycle_nested.nim"

  # Self-hosted lifecycle hook tests (bddy-wcc). Covers 7 scenarios:
  # beforeEach/afterEach/beforeAll/afterAll ordering, afterEach on failure,
  # nested spec outer-before-inner / inner-after-outer, full seq assertion.
  # Note: behavioral (non-self-hosted) sibling lives at tests/lifecycle/test_lifecycle.nim.
  exec "nim c -r tests/test_lifecycle.nim"

  # Example files (bddy-3a4): compile and run as integration corpus.
  for f in exampleFiles:
    exec "nim c -r " & f

task docs, "Generate HTML documentation":
  exec "nim doc --project --index:on --outdir:htmldocs src/bddy.nim"

task examples, "Compile (but do not run) all example files — fast build smoke check":
  # Compile-only subset of what task test does (nim c -r). Use for a quick
  # pre-flight check without paying for the full test suite execution.
  for f in exampleFiles:
    exec "nim c " & f
