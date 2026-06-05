## Exit-code contract: a binary that reports a failing test must exit 1.
import bddy
notifyTestResult(TestResult(suiteName: "s", testName: "t", status: tsFailed,
    message: "intentional failure"))
