## Regression tests for cleanup: raising-exception behavior (bddy-3zm fix-review).
## All tests here intentionally produce tsError or tsFailed results.
## This binary exits with code 1 — checked via gorgeEx in the nimble test task.
##
## Covers:
##   1. Passing test + raising cleanup → exactly one tsError (not tsOk+tsError)
##   2. Failing test + raising cleanup → exactly one tsFailed (test failure wins;
##      cleanup error is discarded so the real failure is not masked)
import bddy

type CollectingFormatter = ref object of OutputFormatter
  started: seq[string]
  results: seq[TestResult]

method testStarted*(f: CollectingFormatter, name: string) {.gcsafe.} =
  f.started.add(name)

method testEnded*(f: CollectingFormatter, r: TestResult) {.gcsafe.} =
  f.results.add(r)

var collector = CollectingFormatter()
resetOutputFormatters()
addOutputFormatter(collector)

spec "cleanup raising tests":
  it "passing test + raising cleanup → single tsError":
    given:
      var x = 1
    act:
      x = 2
    then:
      x == 2
    cleanup:
      raise newException(ValueError, "cleanup boom")

  it "failing test + raising cleanup → single tsFailed (test failure wins)":
    given:
      var y = 0
    then:
      y == 1  # fails
    cleanup:
      raise newException(ValueError, "cleanup also fails")

resetOutputFormatters()

let results = collector.results
let started = collector.started

# Each test must produce exactly one result — guards against double-dispatch
doAssert started.len == 2,
  "expected 2 test starts, got " & $started.len
doAssert results.len == 2,
  "expected 2 test results (one per test), got " & $results.len

# Passing test + raising cleanup → tsError (cleanup error propagates when test passed)
doAssert results[0].status == tsError,
  "passing+raising cleanup should be tsError, got " & $results[0].status

# Failing test + raising cleanup → tsFailed (test failure wins, cleanup error discarded)
doAssert results[1].status == tsFailed,
  "failing+raising cleanup should be tsFailed, got " & $results[1].status

echo "cleanup raising-exception regression tests passed (binary exits 1)"
