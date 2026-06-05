## Conductor dispatch tests: verify formatters receive correct lifecycle events
## and TestResult is built with populated durationSec.
## Note: only tsOk/tsSkipped dispatched here so the binary exits 0.
## tsFailed/tsError → exit-1 contract is covered by tests/exitcode/.
import bddy

type
  RecordingFormatter = ref object of OutputFormatter
    suites: seq[string]
    tests: seq[string]
    failureCheckpoints: seq[seq[string]]
    results: seq[TestResult]
    suiteEndCount: int

method suiteStarted*(f: RecordingFormatter, suiteName: string) {.gcsafe.} =
  f.suites.add(suiteName)

method testStarted*(f: RecordingFormatter, testName: string) {.gcsafe.} =
  f.tests.add(testName)

method failureOccurred*(f: RecordingFormatter, checkpoints: seq[string],
    captures: seq[AssertionCapture], stackTrace: string) {.gcsafe.} =
  f.failureCheckpoints.add(checkpoints)

method testEnded*(f: RecordingFormatter, testResult: TestResult) {.gcsafe.} =
  f.results.add(testResult)

method suiteEnded*(f: RecordingFormatter) {.gcsafe.} =
  inc f.suiteEndCount

let rec = RecordingFormatter()
resetOutputFormatters()  # clear ConsoleFormatter auto-registered by bddy.nim
addOutputFormatter(rec)

# -- suiteStarted dispatches to formatter --
conductorSuiteStarted("Suite1")
doAssert rec.suites == @["Suite1"]

# -- testStarted dispatches to formatter --
conductorTestStarted("test A")
doAssert rec.tests == @["test A"]

# -- passing test: testEnded builds TestResult with durationSec >= 0 --
conductorTestEnded(tsOk)
doAssert rec.results.len == 1
doAssert rec.results[0].suiteName == "Suite1"
doAssert rec.results[0].testName == "test A"
doAssert rec.results[0].status == tsOk
doAssert rec.results[0].durationSec >= 0.0
doAssert rec.results[0].message == ""

# -- skipped test --
conductorTestStarted("test B")
conductorTestEnded(tsSkipped, "reason for skip")
doAssert rec.results.len == 2
doAssert rec.results[1].status == tsSkipped
doAssert rec.results[1].message == "reason for skip"
doAssert rec.results[1].durationSec >= 0.0

# -- failureOccurred dispatches checkpoints --
conductorFailureOccurred(@["x was 5, expected 1"], @[], "traceback here")
doAssert rec.failureCheckpoints.len == 1
doAssert rec.failureCheckpoints[0] == @["x was 5, expected 1"]

# -- suiteEnded dispatches --
conductorSuiteEnded()
doAssert rec.suiteEndCount == 1

# -- bddyHadFailure must be false (only tsOk/tsSkipped dispatched) --
doAssert not bddyHadFailure

echo "conductor tests passed"
