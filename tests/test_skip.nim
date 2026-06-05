## Self-hosted bddy tests for skip() and xit (bddy-flo).
## Written in bddy syntax. Covers 5 scenarios:
##   1. skip() marks test tsSkipped; body after skip() does not run
##   2. xit macro marks test tsSkipped immediately
##   3. Skipped tests counted correctly (2 skipped, 1 passed, 0 failed)
##   4. Skipped tests do NOT cause exit 1 (verified via bddyHadFailure)
##   5. Skip reason is passed to formatters via TestResult.message
##
## This is a top-level smoke test for skip/xit in bddy syntax, parallel to
## tests/test_core.nim. The deeper unit-level skip tests live in
## tests/skip/test_skip.nim; the net-new coverage here is scenario 4
## (bddyHadFailure remains false after a skipped-only run).
##
## Uses a custom collector so result status and message can be checked inline.
## All tests in this file pass or skip — no intentional failures; exits 0.
import bddy

type SkipCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: SkipCollector, r: TestResult) {.gcsafe.} =
  f.results.add(r)
method suiteStarted*(f: SkipCollector, suiteName: string) {.gcsafe.} = discard
method suiteEnded*(f: SkipCollector) {.gcsafe.} = discard
method runEnded*(f: SkipCollector) {.gcsafe.} = discard

var col = SkipCollector()
resetOutputFormatters()
addOutputFormatter(col)

var reachedAfterSkip = false  # must remain false if skip() halts the test body

spec "skip and xit":
  # (1) skip() marks test tsSkipped; body after the call does not execute
  it "skip marks test skipped; body after skip does not run":
    skip("pending impl")
    reachedAfterSkip = true  # must never reach this line

  # (2) xit skips the test immediately (default reason: "pending")
  # xit bodies are type-checked at compile time; discard keeps the body valid
  xit "xit marks test skipped":
    discard

  # control: normal test passes so total-result counts are meaningful
  it "normal test still passes":
    then:
      1 + 1 == 2

resetOutputFormatters()

# (4) skipped tests must not set bddyHadFailure
# (bddyHadFailure → true causes setProgramResult(QuitFailure) → exit 1)
doAssert not bddyHadFailure, "skipped tests set bddyHadFailure unexpectedly"

# (1) body after skip() must not have executed
doAssert not reachedAfterSkip, "body after skip() executed — skip() broken"

let res = col.results
doAssert res.len == 3, "expected 3 results, got " & $res.len

# (3) count results by status
var skipped = 0; var passed = 0; var failed = 0
for r in res:
  case r.status
  of tsSkipped: inc skipped
  of tsOk: inc passed
  of tsFailed, tsError: inc failed
doAssert skipped == 2, "expected 2 skipped, got " & $skipped
doAssert passed  == 1, "expected 1 passed, got "  & $passed
doAssert failed  == 0, "expected 0 failed, got "  & $failed

# (1) skip() → tsSkipped with the custom reason
doAssert res[0].testName == "skip marks test skipped; body after skip does not run",
  "testName[0]: " & res[0].testName
doAssert res[0].status  == tsSkipped,      "status[0]: " & $res[0].status
doAssert res[0].message == "pending impl", "message[0]: " & res[0].message

# (2) xit → tsSkipped with default "pending" reason
doAssert res[1].testName == "xit marks test skipped", "testName[1]: " & res[1].testName
doAssert res[1].status  == tsSkipped, "status[1]: " & $res[1].status
doAssert res[1].message == "pending", "message[1]: " & res[1].message

# control
doAssert res[2].testName == "normal test still passes", "testName[2]: " & res[2].testName
doAssert res[2].status == tsOk, "status[2]: " & $res[2].status

# (5) skip reason reaches the formatter via TestResult.message (verified above)

echo "skip and xit tests passed"
