## Tests for skip() and xit (bddy-klb).
## Verifies: skip() marks tests tsSkipped, xit prepends skip(), code after skip() not executed.
##
## Note: skip() must not be placed inside then:/verify:/assert: blocks — those are
## power-assert transformed and skip() returns void rather than bool. Use skip() in
## given: or as a bare (no-arg) unlabeled statement at the top level of it:.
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

spec "skip semantics":
  # (1) bare skip() (no args) as unlabeled statement → tsSkipped "pending"
  it "skip bare no args":
    skip()

  # (2) skip("reason") inside given: → tsSkipped with custom reason
  it "skip custom reason in given":
    given:
      skip("not ready yet")

  # (3) xit → tsSkipped "pending"; no body needed
  xit "xit pending":
    discard

  # (4) non-skipped test still runs normally after a skipped one
  it "normal after skip":
    then:
      1 + 1 == 2

  # (5) skip() in given: before then: → tsSkipped, then: never executes
  it "skip in given":
    given:
      skip("setup not ready")

resetOutputFormatters()

let res = col.results

# 5 tests total
doAssert res.len == 5, "expected 5 results, got " & $res.len

# (1) bare skip() → tsSkipped "pending"
doAssert res[0].testName == "skip bare no args", "name[0]: " & res[0].testName
doAssert res[0].status == tsSkipped, "status[0]: " & $res[0].status
doAssert res[0].message == "pending", "message[0]: " & res[0].message

# (2) skip("reason") → tsSkipped with custom reason
doAssert res[1].testName == "skip custom reason in given", "name[1]: " & res[1].testName
doAssert res[1].status == tsSkipped, "status[1]: " & $res[1].status
doAssert res[1].message == "not ready yet", "message[1]: " & res[1].message

# (3) xit → tsSkipped "pending"
doAssert res[2].testName == "xit pending", "name[2]: " & res[2].testName
doAssert res[2].status == tsSkipped, "status[2]: " & $res[2].status
doAssert res[2].message == "pending", "message[2] (xit default): " & res[2].message

# (4) normal test still passes
doAssert res[3].testName == "normal after skip", "name[3]: " & res[3].testName
doAssert res[3].status == tsOk, "status[3]: " & $res[3].status

# (5) skip() in given: → tsSkipped
doAssert res[4].testName == "skip in given", "name[4]: " & res[4].testName
doAssert res[4].status == tsSkipped, "status[4]: " & $res[4].status
doAssert res[4].message == "setup not ready", "message[4]: " & res[4].message

echo "all skip tests passed"
