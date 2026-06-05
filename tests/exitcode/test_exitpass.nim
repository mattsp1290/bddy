## Exit-code contract: a binary that reports only passing/skipped tests must exit 0.
import bddy
notifyTestResult(TestResult(suiteName: "s", testName: "t", status: tsOk))
notifyTestResult(TestResult(suiteName: "s", testName: "u", status: tsSkipped,
    message: "skip reason"))
