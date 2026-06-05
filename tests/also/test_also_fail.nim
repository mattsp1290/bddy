## Fixture: also: continuation failing assertions → tsFailed (bddy-r1q).
## Verifies power-assert transform fires for also: after then: and also: after verify:.
## Exits 1 intentionally. Run via gorgeEx; check exit code == 1 and sentinel in stdout.
import bddy
import strutils

type AlsoFailCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: AlsoFailCollector, r: TestResult) {.gcsafe.} =
  f.results.add(r)
method suiteStarted*(f: AlsoFailCollector, name: string) {.gcsafe.} = discard
method suiteEnded*(f: AlsoFailCollector) {.gcsafe.} = discard
method runEnded*(f: AlsoFailCollector) {.gcsafe.} = discard

var col = AlsoFailCollector()
resetOutputFormatters()
addOutputFormatter(col)

spec "also: fail path":
  # (1) also: after then: — failing expression must produce tsFailed + capture message
  it "also after then failing":
    given:
      let x = 5
    act:
      discard
    then:
      x == 5
    also:
      x * x == 99  # false; power-assert should capture "x * x was 25"

  # (2) also: after verify: — failing expression must produce tsFailed
  it "also after verify failing":
    given:
      let y = 3
    verify:
      y == 3
    also:
      y + 1 == 99  # false

  # (3) control: also: after then: passing — must be tsOk
  it "also after then passing":
    given:
      let z = 4
    act:
      discard
    then:
      z == 4
    also:
      z * z == 16

resetOutputFormatters()

let res = col.results
doAssert res.len == 3, "expected 3 results, got " & $res.len
doAssert res[0].status == tsFailed,
  "also after then failing: expected tsFailed, got " & $res[0].status
doAssert res[0].message.contains("x * x"),
  "also after then failing: expected 'x * x' in message, got: " & res[0].message
doAssert res[1].status == tsFailed,
  "also after verify failing: expected tsFailed, got " & $res[1].status
doAssert res[2].status == tsOk,
  "also after then passing: expected tsOk, got " & $res[2].status
echo "also: fail path assertions passed"
