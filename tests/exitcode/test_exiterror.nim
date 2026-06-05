## Exit-code contract: a binary that reports a tsError result must exit 1.
import bddy
notifyTestResult(TestResult(suiteName: "s", testName: "t", status: tsError,
    message: "unexpected exception"))
