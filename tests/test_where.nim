## Self-hosted bddy tests for where: data tables (bddy-5lu).
## Written in bddy syntax. Covers 7 scenarios:
##   1. Multi-column where: table with 3+ rows
##   2. Single-column where: table
##   3. Name interpolation in test names (#col)
##   4. ## escape in test names (## → literal #)
##   5. Mixed numeric types across rows (each row is an independent block)
##   6. Row-indexed test names [0],[1],... appear in formatter output
##   7. where: combined with beforeEach lifecycle hook (fires for each row)
##
## Uses a custom collector to verify result names and statuses inline.
## All tests pass — exits 0.
import bddy

type WhereCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: WhereCollector, r: TestResult) {.gcsafe.} =
  f.results.add(r)
method suiteStarted*(f: WhereCollector, suiteName: string) {.gcsafe.} = discard
method suiteEnded*(f: WhereCollector) {.gcsafe.} = discard
method runEnded*(f: WhereCollector) {.gcsafe.} = discard

var col = WhereCollector()
resetOutputFormatters()
addOutputFormatter(col)

# (7) Counter for beforeEach — must fire once per row
var beforeEachCount = 0

spec "where: data tables":
  # (7) lifecycle hook fires for each row
  beforeEach:
    beforeEachCount += 1

  # (1, 3, 6) Multi-column table with 3 rows; name interpolation; [N] index suffix
  it "sum(#a, #b) == #expected":
    given:
      let result = a + b
    then:
      result == expected
    where:
      a  | b  | expected
      1  | 2  | 3
      10 | 20 | 30
      99 | 1  | 100

  # (2, 6) Single-column table; [N] index suffix
  it "value=#v is positive":
    then:
      v > 0
    where:
      v
      1
      42
      100

  # (4) ## → literal # in test name; #x → cell repr
  it "score=##100 item=#x":
    then:
      x > 0
    where:
      x
      5
      10

  # (5) Mixed numeric types: each row compiles independently with its own type.
  # `($val).len > 0` exercises the binding at runtime (len>0 holds for all numeric reprs).
  it "mixed type val=#val":
    then:
      ($val).len > 0
    where:
      val
      1
      3.14
      100

resetOutputFormatters()
doAssert not bddyHadFailure, "a where: row reported tsFailed or tsError"

let res = col.results
# 3 rows (sum) + 3 rows (single-col) + 2 rows (##escape) + 3 rows (mixed) = 11
doAssert res.len == 11, "expected 11 results, got " & $res.len

# (1,3,6) Multi-column: check name interpolation and [N] index suffix
doAssert res[0].testName == "sum(1, 2) == 3 [0]",  "name[0]: " & res[0].testName
doAssert res[0].status == tsOk,                    "status[0]: " & $res[0].status
doAssert res[1].testName == "sum(10, 20) == 30 [1]", "name[1]: " & res[1].testName
doAssert res[1].status == tsOk,                     "status[1]: " & $res[1].status
doAssert res[2].testName == "sum(99, 1) == 100 [2]", "name[2]: " & res[2].testName
doAssert res[2].status == tsOk,                     "status[2]: " & $res[2].status

# (2,6) Single-column: name and [N] index
doAssert res[3].testName == "value=1 is positive [0]",   "name[3]: " & res[3].testName
doAssert res[3].status == tsOk,                          "status[3]: " & $res[3].status
doAssert res[4].testName == "value=42 is positive [1]",  "name[4]: " & res[4].testName
doAssert res[4].status == tsOk,                          "status[4]: " & $res[4].status
doAssert res[5].testName == "value=100 is positive [2]", "name[5]: " & res[5].testName
doAssert res[5].status == tsOk,                          "status[5]: " & $res[5].status

# (4) ## escape: ## → literal # in test name
doAssert res[6].testName == "score=#100 item=5 [0]",  "name[6] (## escape): " & res[6].testName
doAssert res[6].status == tsOk,                        "status[6]: " & $res[6].status
doAssert res[7].testName == "score=#100 item=10 [1]", "name[7] (## escape): " & res[7].testName
doAssert res[7].status == tsOk,                       "status[7]: " & $res[7].status

# (5) Mixed types: all rows pass
doAssert res[8].status == tsOk,  "status[8] (mixed val=1): " & $res[8].status
doAssert res[9].status == tsOk,  "status[9] (mixed val=3.14): " & $res[9].status
doAssert res[10].status == tsOk, "status[10] (mixed val=100): " & $res[10].status

# (7) beforeEach fired once per row across all 11 rows
doAssert beforeEachCount == 11, "beforeEach count: " & $beforeEachCount

echo "where: data table tests passed"
