## Acceptance tests for spec/it DSL macros (bddy-4f6).
## All tests in this file should PASS — exit code 0 expected.
## Failure-format verification belongs to test_transform_dj2; exit-code
## behavior belongs to tests/exitcode/. This test verifies the DSL wiring:
## spec/it compile and dispatch lifecycle calls, thrown/notThrown work,
## xit is skipped, results have correct suite/test names.
import bddy

var cleanupRanFlag = false  # observed from outside the it block

type CollectingFormatter = ref object of OutputFormatter
  results: seq[TestResult]
  suites:  seq[string]

method suiteStarted*(f: CollectingFormatter, name: string) {.gcsafe.} =
  f.suites.add(name)

method testEnded*(f: CollectingFormatter, r: TestResult) {.gcsafe.} =
  f.results.add(r)

var collector = CollectingFormatter()
resetOutputFormatters()
addOutputFormatter(collector)

spec "DSL acceptance":
  it "passes when assertion holds":
    given:
      let x = 42
    then:
      x == 42

  it "handles multi-block given/act/then":
    given:
      var total = 0
    act:
      total = 1 + 1
    then:
      total == 2

  it "captures act exception for thrown check":
    act:
      raise newException(KeyError, "missing key")
    then:
      thrown(KeyError)

  it "notThrown passes when no exception raised":
    act:
      discard "no exception"
    then:
      notThrown(KeyError)

  it "let e = thrown(T) binds exception and clears seam":
    act:
      raise newException(KeyError, "binding test")
    then:
      let e = thrown(KeyError)
      e != nil
      e.msg == "binding test"

  it "given: var visible in act: and then: (shared block scope)":
    given:
      var counter = 10
    act:
      counter += 5
    then:
      counter == 15

  it "cleanup: body runs after test body":
    given:
      var log: seq[string] = @[]
    act:
      log.add("act")
    then:
      log == @["act"]
    cleanup:
      log.add("cleanup")
      cleanupRanFlag = true

  xit "pending test is skipped without running body":
    then:
      1 == 2  # would fail if executed

resetOutputFormatters()

let results = collector.results
let suites  = collector.suites

# Suite lifecycle
doAssert suites.len == 1,
  "expected 1 suite, got " & $suites.len
doAssert suites[0] == "DSL acceptance",
  "wrong suite name: " & suites[0]

# Test count and names
doAssert results.len == 8,
  "expected 8 test results, got " & $results.len

doAssert results[0].status == tsOk,
  "test 1 should pass, got " & $results[0].status
doAssert results[0].testName == "passes when assertion holds",
  "wrong test name: " & results[0].testName

doAssert results[1].status == tsOk,
  "test 2 should pass, got " & $results[1].status

doAssert results[2].status == tsOk,
  "thrown(KeyError) should pass, got " & $results[2].status

doAssert results[3].status == tsOk,
  "notThrown(KeyError) should pass, got " & $results[3].status

doAssert results[4].status == tsOk,
  "let e = thrown(T) should pass, got " & $results[4].status

doAssert results[5].status == tsOk,
  "shared block scope should pass, got " & $results[5].status

doAssert results[6].status == tsOk,
  "cleanup: test should pass, got " & $results[6].status

doAssert results[7].status == tsSkipped,
  "xit test should be skipped, got " & $results[7].status

doAssert cleanupRanFlag,
  "cleanup body should have run and set cleanupRanFlag"

echo "all dsl acceptance tests passed"
