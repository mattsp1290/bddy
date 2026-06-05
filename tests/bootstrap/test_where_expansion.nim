## Bootstrap structural tests for where: table macro expansion (bddy-ttz).
##
## This is the bootstrap/smoke tier: it verifies the contract at the DSL surface
## using the exact examples from the task spec. Deeper codegen guarantees (mixed-type
## independent blocks, ## escape, cleanup/thrown combos) live in tests/where/ which
## owns the feature tier.
##
## Covers all 7 requirements from the task:
## (1) 3-column table with 3 data rows → N independent block: scopes
##     (structural independence proven in tests/where/test_where_codegen.nim via
##     mixed-type columns: int/string/float; this file verifies per-row bindings
##     and distinct TestResults)
## (2) test names appended with [0], [1], [2]
## (3) column idents in scope inside each block (assertions use them)
## (4) column-count mismatch → macros.error   [gorgeEx in bddy.nimble]
## (5) header-only table → macros.error        [gorgeEx in bddy.nimble]
## (6) name interpolation: 'max(#a,#b)==#c' substitutes cell repr correctly
## (7) '##' escapes to a literal '#' in test names
##
## Items (4) and (5) are already verified as compile-failure tests in bddy.nimble;
## this file covers the remaining runtime checks.
import bddy

type WCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: WCollector, r: TestResult) {.gcsafe.} =
  f.results.add(r)

method suiteStarted*(f: WCollector, name: string) {.gcsafe.} = discard
method suiteEnded*(f: WCollector) {.gcsafe.} = discard
method runEnded*(f: WCollector) {.gcsafe.} = discard

var col = WCollector()
resetOutputFormatters()
addOutputFormatter(col)

spec "where: expansion":
  # (1)(2)(3)(6): 3-column table, 3 rows, max(#a,#b)==#c interpolation, column idents in scope
  it "max(#a,#b)==#c":
    then:
      max(a, b) == c
    where:
      a | b | c
      3 | 5 | 5
      8 | 2 | 8
      4 | 4 | 4

  # (7): ## → literal # in test name; column #x is interpolated
  it "##hash and #x":
    then:
      x > 0
    where:
      x
      42

resetOutputFormatters()

let res = col.results

# (1)(2): 3 rows + 1 row = 4 total test results
doAssert res.len == 4, "expected 4 test results, got " & $res.len

# (6): name interpolation for max(#a,#b)==#c
doAssert res[0].testName == "max(3,5)==5 [0]",
  "wrong name[0]: " & res[0].testName
doAssert res[1].testName == "max(8,2)==8 [1]",
  "wrong name[1]: " & res[1].testName
doAssert res[2].testName == "max(4,4)==4 [2]",
  "wrong name[2]: " & res[2].testName

# (1)(3): column idents were in scope — assertions passed → tsOk
for i in 0..2:
  doAssert res[i].status == tsOk,
    "max row " & $i & " should be tsOk, got " & $res[i].status

# (7): ## → literal #, #x → cell repr (42)
doAssert res[3].testName == "#hash and 42 [0]",
  "wrong name[3] (## escape): " & res[3].testName
doAssert res[3].status == tsOk,
  "escape test should be tsOk, got " & $res[3].status

echo "all where: expansion bootstrap tests passed"
