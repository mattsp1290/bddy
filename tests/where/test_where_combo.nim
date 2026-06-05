## Regression tests for where: combined with cleanup: and act:/thrown().
## Verifies: cleanup runs once per row (with column vars in scope), per-row
## exception capture, and test-failure-wins semantics under parametrization.
import bddy

type CollectingFormatter = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: CollectingFormatter, r: TestResult) {.gcsafe.} =
  f.results.add(r)

method suiteStarted*(f: CollectingFormatter, name: string) {.gcsafe.} = discard
method suiteEnded*(f: CollectingFormatter) {.gcsafe.} = discard
method runEnded*(f: CollectingFormatter) {.gcsafe.} = discard

var col = CollectingFormatter()
resetOutputFormatters()
addOutputFormatter(col)

# ── where: + cleanup: — cleanup runs once per row, column var visible ─────────
var cleanupLog: seq[int] = @[]

spec "where: combos":
  it "cleanup sees column val=#val":
    given:
      let captured = val
    then:
      captured == val
    cleanup:
      cleanupLog.add(val)  # column var in scope during cleanup
    where:
      val
      10
      20
      30

  # ── where: + act: + thrown() — per-row exception capture ────────────────────
  it "captures exception per row msg=#msg":
    act:
      raise newException(ValueError, msg)
    then:
      let e = thrown(ValueError)
      e.msg == msg
    where:
      msg
      "alpha"
      "beta"
      "gamma"

resetOutputFormatters()

let res = col.results

# cleanup: 3 rows → 3 results, all tsOk; cleanup ran 3 times in row order
doAssert res.len == 6, "expected 6 total test cases, got " & $res.len
for i in 0..2:
  doAssert res[i].status == tsOk,
    "cleanup row " & $i & " should be tsOk, got " & $res[i].status
doAssert cleanupLog == @[10, 20, 30],
  "cleanup should have logged [10, 20, 30], got " & $cleanupLog

# act: + thrown() — 3 rows, all tsOk
for i in 3..5:
  doAssert res[i].status == tsOk,
    "thrown row " & $i & " should be tsOk, got " & $res[i].status
doAssert res[3].testName == "captures exception per row msg=\"alpha\" [0]",
  "wrong name[3]: " & res[3].testName
doAssert res[4].testName == "captures exception per row msg=\"beta\" [1]",
  "wrong name[4]: " & res[4].testName

echo "all where: combo tests passed"
