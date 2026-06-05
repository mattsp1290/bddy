## Error-mode tests for the DSL macros (bddy-4f6 fix-review).
## All tests here intentionally produce tsError or tsFailed results.
## This binary exits with code 1 — checked by the nimble test task via gorgeEx.
import bddy

type CollectingFormatter = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: CollectingFormatter, r: TestResult) {.gcsafe.} =
  f.results.add(r)

var collector = CollectingFormatter()
resetOutputFormatters()
addOutputFormatter(collector)

spec "DSL error modes":
  it "unconsumed act exception becomes tsError":
    act:
      raise newException(ValueError, "unexpected boom")
    # No thrown() check — bddyCaughtExc stays set → re-raise → tsError

  it "failing assertion becomes tsFailed":
    then:
      1 == 2

resetOutputFormatters()

let results = collector.results
doAssert results.len == 2,
  "expected 2 results, got " & $results.len
doAssert results[0].status == tsError,
  "unconsumed act exception should be tsError, got " & $results[0].status
doAssert results[0].testName == "unconsumed act exception becomes tsError",
  "wrong test name: " & results[0].testName
doAssert results[1].status == tsFailed,
  "failing assertion should be tsFailed, got " & $results[1].status

echo "all dsl error-mode tests passed (binary exits 1 due to recorded failures)"
