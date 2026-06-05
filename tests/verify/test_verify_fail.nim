## Fixture: verify:/assert: failing expressions → tsFailed (bddy-70m).
## This binary has deliberate failures → exits 1.
## Run via gorgeEx; check exit code == 1 and stdout shows expected results.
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

spec "verify fail path":
  it "verify failing":
    verify:
      1 == 2

  it "assert failing":
    assert:
      "abc".len == 99

  it "verify passing (control)":
    verify:
      1 == 1

resetOutputFormatters()

let res = col.results
doAssert res.len == 3, "expected 3 results, got " & $res.len
doAssert res[0].status == tsFailed, "verify failing: expected tsFailed, got " & $res[0].status
doAssert res[1].status == tsFailed, "assert failing: expected tsFailed, got " & $res[1].status
doAssert res[2].status == tsOk,     "passing control: expected tsOk, got " & $res[2].status
echo "verify fail path assertions passed"
