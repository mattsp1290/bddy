## Tests for also: continuation block semantics (bddy-r1q).
## also: inherits the transformation mode of the most recently preceding
## non-also: block: given: → plain setup, act: → captured action, then:/verify: → power-asserted.
import bddy

type AlsoCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: AlsoCollector, r: TestResult) {.gcsafe.} =
  f.results.add(r)
method suiteStarted*(f: AlsoCollector, name: string) {.gcsafe.} = discard
method suiteEnded*(f: AlsoCollector) {.gcsafe.} = discard
method runEnded*(f: AlsoCollector) {.gcsafe.} = discard

var col = AlsoCollector()
resetOutputFormatters()
addOutputFormatter(col)

spec "also: continuation semantics":
  # (1) also: after given: is plain setup — no assertion, vars in block scope
  it "also after given is plain setup":
    given:
      var x = 1
    also:
      x = 2
    then:
      x == 2

  # (2) also: after act: extends the act phase (captured action)
  it "also after act extends act phase":
    given:
      var log: seq[string]
    act:
      log.add("first")
    also:
      log.add("second")
    then:
      log == @["first", "second"]

  # (3) also: after then: is power-asserted
  it "also after then is power-asserted":
    given:
      let x = 5
    act:
      discard
    then:
      x == 5
    also:
      x * x == 25

  # (4) also: after verify: is power-asserted
  it "also after verify is power-asserted":
    given:
      let y = 3
    verify:
      y == 3
    also:
      y + 1 == 4

  # (5) multiple also: chains — each inherits the most recent non-also: mode
  it "multiple also after given":
    given:
      var acc = 0
    also:
      acc += 10
    also:
      acc += 5
    then:
      acc == 15

  # (6) also: after act: captures exceptions independently
  it "also after act captures exception":
    act:
      discard
    also:
      discard
    then:
      notThrown(ValueError)

resetOutputFormatters()

let res = col.results
doAssert res.len == 6, "expected 6 results, got " & $res.len

doAssert res[0].testName == "also after given is plain setup"
doAssert res[0].status == tsOk, "status[0]: " & $res[0].status

doAssert res[1].testName == "also after act extends act phase"
doAssert res[1].status == tsOk, "status[1]: " & $res[1].status

doAssert res[2].testName == "also after then is power-asserted"
doAssert res[2].status == tsOk, "status[2]: " & $res[2].status

doAssert res[3].testName == "also after verify is power-asserted"
doAssert res[3].status == tsOk, "status[3]: " & $res[3].status

doAssert res[4].testName == "multiple also after given"
doAssert res[4].status == tsOk, "status[4]: " & $res[4].status

doAssert res[5].testName == "also after act captures exception"
doAssert res[5].status == tsOk, "status[5]: " & $res[5].status

echo "all also: continuation tests passed"
