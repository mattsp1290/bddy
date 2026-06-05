## Tests for ConsoleFormatter (bddy-gff).
## Verifies output format for pass/fail/skip/error, stream configuration,
## and that failure checkpoints appear in the expected format.
import bddy
import std/strutils
import std/tempfiles
import std/os

proc captureConsole(body: proc(f: ConsoleFormatter)): string =
  let (tmpFile, path) = createTempFile("bddy_console_", ".txt")
  defer:
    tmpFile.close()
    try: removeFile(path) except: discard
  let cf = newConsoleFormatter(tmpFile)
  body(cf)
  tmpFile.flushFile()
  result = readFile(path)

# suite name appears
block:
  let got = captureConsole(proc(cf: ConsoleFormatter) =
    cf.suiteStarted("My Suite"))
  doAssert "Suite: My Suite" in got,
    "expected 'Suite: My Suite' in: " & got

# passing test prints check mark
block:
  let got = captureConsole(proc(cf: ConsoleFormatter) =
    cf.testStarted("my test")
    cf.testEnded(TestResult(testName: "my test", status: tsOk)))
  doAssert "my test" in got, "expected test name in: " & got
  doAssert "\xe2\x9c\x93" in got, "expected checkmark in: " & got

# failing test prints message (real production path — no failureOccurred call)
# In real runs, the power-assert detail is in testResult.message (from AssertionDefect);
# conductorFailureOccurred is never called, so pendingCheckpoints is always empty.
block:
  let msg = "tests/foo.nim(10, 3): Check failed: x == y\nx was 5"
  let got = captureConsole(proc(cf: ConsoleFormatter) =
    cf.testStarted("failing test")
    cf.testEnded(TestResult(testName: "failing test", status: tsFailed, message: msg)))
  doAssert "failing test" in got, "expected test name in: " & got
  doAssert "Check failed: x == y" in got, "expected check-style line in: " & got
  doAssert "x was 5" in got, "expected capture line in: " & got

# failing test also prints via failureOccurred (future checkpoint path)
block:
  let got = captureConsole(proc(cf: ConsoleFormatter) =
    cf.testStarted("failing via checkpoints")
    cf.failureOccurred(@["tests/foo.nim(10, 3): Check failed: a == b"], @[], "")
    cf.testEnded(TestResult(testName: "failing via checkpoints", status: tsFailed)))
  doAssert "Check failed: a == b" in got, "checkpoint path: " & got

# skipped test prints dash
block:
  let got = captureConsole(proc(cf: ConsoleFormatter) =
    cf.testStarted("skipped test")
    cf.testEnded(TestResult(testName: "skipped test", status: tsSkipped)))
  doAssert "skipped test" in got
  doAssert "  - " in got, "expected '  - ' marker in: " & got

# error test prints ERROR marker and message
block:
  let got = captureConsole(proc(cf: ConsoleFormatter) =
    cf.testStarted("error test")
    cf.testEnded(TestResult(testName: "error test", status: tsError,
        message: "unexpected NilAccessDefect")))
  doAssert "error test" in got
  doAssert "[ERROR]" in got, "expected [ERROR] in: " & got
  doAssert "unexpected NilAccessDefect" in got

# checkpoints cleared between tests (no bleed-over)
block:
  let got = captureConsole(proc(cf: ConsoleFormatter) =
    cf.testStarted("test 1")
    cf.failureOccurred(@["Check failed: 1 == 2"], @[], "")
    cf.testEnded(TestResult(testName: "test 1", status: tsFailed))
    cf.testStarted("test 2")
    cf.testEnded(TestResult(testName: "test 2", status: tsOk)))
  let lines = got.splitLines()
  var seenTest2 = false
  var bleedOver = false
  for line in lines:
    if "test 2" in line: seenTest2 = true
    if seenTest2 and "Check failed" in line: bleedOver = true
  doAssert not bleedOver,
    "checkpoint from test 1 must not appear after test 2"

# stream field is settable
block:
  let (tmpFile, path) = createTempFile("bddy_stream_", ".txt")
  defer:
    tmpFile.close()
    try: removeFile(path) except: discard
  let cf = newConsoleFormatter(tmpFile)
  doAssert cf.stream == tmpFile, "stream field should be set to provided file"

echo "all console formatter tests passed"
