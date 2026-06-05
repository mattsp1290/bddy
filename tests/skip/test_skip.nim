## Tests for skip() and xit (bddy-klb).
## Verifies: skip() marks tests tsSkipped, xit prepends skip(), code after skip() not executed.
##
## Placement rules for skip():
## - Works as a bare statement inside it: (both skip() and skip("reason")).
## - Works inside given: at any position.
## - Do NOT use inside then:/verify:/assert: — power-assert transformer wraps calls
##   as bool assertions; skip() returns void and causes a compile-time type error.
## - Do NOT use inside act: — use given: instead (act: re-raises skip, but it
##   interacts with thrown() checks in surprising ways).
import bddy

type SkipCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: SkipCollector, r: TestResult) {.gcsafe.} =
  f.results.add(r)

method suiteStarted*(f: SkipCollector, name: string) {.gcsafe.} = discard
method suiteEnded*(f: SkipCollector) {.gcsafe.} = discard
method runEnded*(f: SkipCollector) {.gcsafe.} = discard

var col = SkipCollector()
resetOutputFormatters()
addOutputFormatter(col)

# Sentinel to verify that code after skip() never executes.
var reachedAfterSkip = false

spec "skip semantics":
  # (1) bare skip() (no args) as unlabeled statement → tsSkipped "pending"
  it "skip bare no args":
    skip()

  # (2) skip("reason") as bare unlabeled statement → tsSkipped with custom reason
  it "skip bare with reason":
    skip("not ready yet")

  # (3) skip("reason") inside given: → tsSkipped with custom reason
  it "skip custom reason in given":
    given:
      skip("given not ready")

  # (4) xit → tsSkipped "pending"; no body needed
  xit "xit pending":
    discard

  # (5) non-skipped test still runs normally after a skipped one
  it "normal after skip":
    then:
      1 + 1 == 2

  # (6) skip() in given: before then: → tsSkipped, then: never executes
  it "skip in given":
    given:
      skip("setup not ready")

  # (7) skip() in act: → tsSkipped (BddySkipError is re-raised by act: handler)
  it "skip in act":
    act:
      skip("act not ready")

  # (8) code after skip() must NOT execute (verified by external sentinel below)
  it "code after skip not executed":
    skip()
    reachedAfterSkip = true  # must never run

resetOutputFormatters()

# Sentinel check: must come before doAsserts so a stray failure is reported clearly.
doAssert not reachedAfterSkip, "code after skip() was executed — skip is broken"

let res = col.results

# 8 tests total
doAssert res.len == 8, "expected 8 results, got " & $res.len

# (1) bare skip() → tsSkipped "pending"
doAssert res[0].testName == "skip bare no args", "name[0]: " & res[0].testName
doAssert res[0].status == tsSkipped, "status[0]: " & $res[0].status
doAssert res[0].message == "pending", "message[0]: " & res[0].message

# (2) bare skip("reason") → tsSkipped with custom reason
doAssert res[1].testName == "skip bare with reason", "name[1]: " & res[1].testName
doAssert res[1].status == tsSkipped, "status[1]: " & $res[1].status
doAssert res[1].message == "not ready yet", "message[1]: " & res[1].message

# (3) skip("reason") in given: → tsSkipped
doAssert res[2].testName == "skip custom reason in given", "name[2]: " & res[2].testName
doAssert res[2].status == tsSkipped, "status[2]: " & $res[2].status
doAssert res[2].message == "given not ready", "message[2]: " & res[2].message

# (4) xit → tsSkipped "pending"
doAssert res[3].testName == "xit pending", "name[3]: " & res[3].testName
doAssert res[3].status == tsSkipped, "status[3]: " & $res[3].status
doAssert res[3].message == "pending", "message[3] (xit default): " & res[3].message

# (5) normal test still passes
doAssert res[4].testName == "normal after skip", "name[4]: " & res[4].testName
doAssert res[4].status == tsOk, "status[4]: " & $res[4].status

# (6) skip() in given: → tsSkipped
doAssert res[5].testName == "skip in given", "name[5]: " & res[5].testName
doAssert res[5].status == tsSkipped, "status[5]: " & $res[5].status
doAssert res[5].message == "setup not ready", "message[5]: " & res[5].message

# (7) skip() in act: → tsSkipped (re-raised by act: handler)
doAssert res[6].testName == "skip in act", "name[6]: " & res[6].testName
doAssert res[6].status == tsSkipped, "status[6]: " & $res[6].status
doAssert res[6].message == "act not ready", "message[6]: " & res[6].message

# (8) code after skip() not executed (also verified by sentinel above)
doAssert res[7].testName == "code after skip not executed", "name[7]: " & res[7].testName
doAssert res[7].status == tsSkipped, "status[7]: " & $res[7].status

echo "all skip tests passed"
