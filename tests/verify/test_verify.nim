## Tests for verify:/assert: combined act+then blocks (bddy-70m).
## verify:/assert: are pure-function shorthands: power-assert the body for pure
## function testing. thrown()/notThrown() require explicit act:/then: blocks.
## This file covers passing-only cases; see test_verify_fail.nim for failure path.
import bddy

type VerifyCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: VerifyCollector, r: TestResult) {.gcsafe.} =
  f.results.add(r)
method suiteStarted*(f: VerifyCollector, name: string) {.gcsafe.} = discard
method suiteEnded*(f: VerifyCollector) {.gcsafe.} = discard
method runEnded*(f: VerifyCollector) {.gcsafe.} = discard

var col = VerifyCollector()
resetOutputFormatters()
addOutputFormatter(col)

spec "verify: and assert: semantics":
  # (1) verify: passes on true expression
  it "verify passing expression":
    verify:
      1 + 1 == 2

  # (2) verify: with multiple assertions
  it "verify multiple assertions":
    verify:
      1 == 1
      "hello".len == 5

  # (3) assert: is an alias for verify:
  it "assert alias passing":
    assert:
      3 * 3 == 9

  # (4) verify: with given: (given: vars visible in verify:)
  it "verify with given":
    given:
      let x = 42
    verify:
      x == 42

  # (5) verify: with where: table (correct format: no leading/trailing pipes)
  it "verify #a + #b == #c":
    verify:
      a + b == c
    where:
      a  | b  | c
      1  | 2  | 3
      5  | 5  | 10

  # (6) verify: with cleanup:
  it "verify with cleanup":
    given:
      var cleaned = false
    verify:
      1 == 1
    cleanup:
      cleaned = true

  # (7) Normal it (act:/then:) still works alongside spec using verify:
  it "normal act then after verify":
    given:
      let y = 10
    act:
      discard
    then:
      y == 10

resetOutputFormatters()

let res = col.results
# (5) where: row expands to 2 rows: total = 6 named + 2 expanded = 8
doAssert res.len == 8, "expected 8 results, got " & $res.len

doAssert res[0].testName == "verify passing expression"
doAssert res[0].status == tsOk, "status[0]: " & $res[0].status

doAssert res[1].testName == "verify multiple assertions"
doAssert res[1].status == tsOk, "status[1]: " & $res[1].status

doAssert res[2].testName == "assert alias passing"
doAssert res[2].status == tsOk, "status[2]: " & $res[2].status

doAssert res[3].testName == "verify with given"
doAssert res[3].status == tsOk, "status[3]: " & $res[3].status

# where: expands to rows [4] and [5]
doAssert res[4].testName == "verify 1 + 2 == 3 [0]", "testName[4]: " & res[4].testName
doAssert res[4].status == tsOk, "status[4]: " & $res[4].status
doAssert res[5].testName == "verify 5 + 5 == 10 [1]", "testName[5]: " & res[5].testName
doAssert res[5].status == tsOk, "status[5]: " & $res[5].status

doAssert res[6].testName == "verify with cleanup"
doAssert res[6].status == tsOk, "status[6]: " & $res[6].status

doAssert res[7].testName == "normal act then after verify"
doAssert res[7].status == tsOk, "status[7]: " & $res[7].status

echo "all verify tests passed"
