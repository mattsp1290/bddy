## Acceptance tests for where: per-row block codegen (bddy-8ww).
## Uses CollectingFormatter to capture test names and statuses at runtime.
## Covers: 3-row parametrization, name interpolation (#col), mixed-type
## independent blocks, and ## → literal # escape in test names.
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

# ── primary: 3-row table, name interpolation (#a,#b,#c), variable bindings ──
spec "where: codegen":
  it "add(#a,#b)==#c":
    given:
      let sum = a + b
    then:
      sum == c
    where:
      a | b | c
      1 | 2 | 3
      4 | 5 | 9
      10 | 20 | 30

  # ── mixed-type single-column: independent blocks compile without type unification ──
  it "mixed types val=#val":
    where:
      val
      42
      "hello"
      3.14

  # ── ## → literal # in test name; #x → cell repr ──────────────────────────
  it "score=##100 val=#x":
    then:
      x > 0
    where:
      x
      1
      2
      3

resetOutputFormatters()

let res = col.results

# 3 + 3 + 3 = 9 test cases total
doAssert res.len == 9, "expected 9 test cases, got " & $res.len

# ── check add(#a,#b)==#c rows ────────────────────────────────────────────────
doAssert res[0].testName == "add(1,2)==3 [0]",
  "wrong name[0]: " & res[0].testName
doAssert res[1].testName == "add(4,5)==9 [1]",
  "wrong name[1]: " & res[1].testName
doAssert res[2].testName == "add(10,20)==30 [2]",
  "wrong name[2]: " & res[2].testName
for i in 0..2:
  doAssert res[i].status == tsOk,
    "add row " & $i & " should be tsOk, got " & $res[i].status

# ── check mixed-type rows: all tsOk (proves independent-block codegen) ───────
for i in 3..5:
  doAssert res[i].status == tsOk,
    "mixed-type row " & $i & " should be tsOk, got " & $res[i].status
doAssert res[3].testName == "mixed types val=42 [0]",
  "wrong name[3]: " & res[3].testName
doAssert res[4].testName == """mixed types val="hello" [1]""",
  "wrong name[4]: " & res[4].testName
doAssert res[5].testName == "mixed types val=3.14 [2]",
  "wrong name[5]: " & res[5].testName

# ── check ## → literal # and #x interpolation ────────────────────────────────
doAssert res[6].testName == "score=#100 val=1 [0]",
  "wrong name[6]: " & res[6].testName
doAssert res[7].testName == "score=#100 val=2 [1]",
  "wrong name[7]: " & res[7].testName
doAssert res[8].testName == "score=#100 val=3 [2]",
  "wrong name[8]: " & res[8].testName
for i in 6..8:
  doAssert res[i].status == tsOk,
    "score row " & $i & " should be tsOk, got " & $res[i].status

echo "all where: codegen tests passed"
