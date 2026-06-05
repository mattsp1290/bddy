## Tests for TapFormatter (bddy-esc).
## Verifies TAP 13 format via direct-API calls (no DSL), using temp files.
## Pattern mirrors tests/junit/test_junit.nim.
import bddy
import std/strutils
import std/tempfiles
import std/os

proc captureTap(body: proc(f: TapFormatter)): string =
  let (tmpFile, path) = createTempFile("bddy_tap_", ".txt")
  let tf = newTapFormatter(tmpFile)
  body(tf)
  tf.runEnded()
  tmpFile.close()
  defer:
    try: removeFile(path) except: discard
  result = readFile(path)

proc countTestLines(s: string): int =
  ## Count TAP test result lines (^ok ... or ^not ok ...).
  for line in s.splitLines():
    if line.startsWith("ok ") or line.startsWith("not ok "):
      inc result

# Empty run: version header and 1..0 plan, no test lines
block:
  let got = captureTap(proc(f: TapFormatter) = discard)
  doAssert got.startsWith("TAP version 13\n"), "expected TAP header: " & got
  let lines = got.splitLines()
  doAssert lines[0] == "TAP version 13", "line 0 must be version: " & lines[0]
  doAssert lines[1] == "1..0", "line 1 must be 1..0 plan: " & lines[1]
  doAssert countTestLines(got) == 0, "empty run has no test lines"

# Single passing test: ok 1, plan 1..1, count matches
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("my suite")
    f.testStarted("passes")
    f.testEnded(TestResult(suiteName: "my suite", testName: "passes", status: tsOk)))
  let lines = got.splitLines()
  doAssert lines[0] == "TAP version 13", "version: " & lines[0]
  doAssert lines[1] == "1..1", "plan 1..1: " & lines[1]
  doAssert lines[2] == "ok 1 - my suite: passes", "ok line: " & lines[2]
  doAssert countTestLines(got) == 1, "one test = one test line"
  doAssert "not ok" notin got, "passing test has no not-ok"

# Failing test: not ok, YAML diagnostic block, plan and count correct
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("Suite")
    f.testStarted("failing")
    f.testEnded(TestResult(suiteName: "Suite", testName: "failing",
        status: tsFailed, message: "expected 1 got 2")))
  let lines = got.splitLines()
  doAssert lines[0] == "TAP version 13", "version: " & lines[0]
  doAssert lines[1] == "1..1", "plan: " & lines[1]
  doAssert lines[2] == "not ok 1 - Suite: failing", "not ok line: " & lines[2]
  doAssert lines[3] == "  ---", "YAML open: " & lines[3]
  doAssert "expected 1 got 2" in got, "message in YAML: " & got
  doAssert "severity: fail" in got, "severity: " & got
  doAssert lines[^2] == "  ...", "YAML close: " & lines[^2]
  doAssert countTestLines(got) == 1, "one test = one test line"

# Error test: also emits not ok + YAML
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("E")
    f.testStarted("err")
    f.testEnded(TestResult(suiteName: "E", testName: "err",
        status: tsError, message: "NilAccess")))
  doAssert "not ok 1 - E: err" in got, "not ok for error: " & got
  doAssert "NilAccess" in got, "error message in YAML: " & got
  doAssert "severity: fail" in got, "severity: " & got
  doAssert countTestLines(got) == 1, "one error = one test line"

# Skipped test: ok line with # SKIP directive, no not-ok, count correct
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("Skips")
    f.testStarted("pending")
    f.testEnded(TestResult(suiteName: "Skips", testName: "pending",
        status: tsSkipped, message: "not yet")))
  doAssert "ok 1 - Skips: pending # SKIP not yet" in got, "SKIP line: " & got
  doAssert "not ok" notin got, "skipped emits ok, not not-ok"
  doAssert countTestLines(got) == 1, "one skipped = one test line"

# Skipped with empty message: falls back to 'skipped'
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("S")
    f.testStarted("t")
    f.testEnded(TestResult(suiteName: "S", testName: "t",
        status: tsSkipped, message: "")))
  doAssert "# SKIP skipped" in got, "empty message falls back to 'skipped': " & got

# AssertionCaptures in YAML diagnostic block
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("Cap")
    f.testStarted("cap test")
    f.failureOccurred(@["check"],
      @[AssertionCapture(source: "x", value: "5"),
        AssertionCapture(source: "expected", value: "10")], "")
    f.testEnded(TestResult(suiteName: "Cap", testName: "cap test",
        status: tsFailed, message: "x != expected")))
  doAssert "AssertionCaptures:" in got, "AssertionCaptures section: " & got
  doAssert "'x': '5'" in got, "capture x=5: " & got
  doAssert "'expected': '10'" in got, "capture expected=10: " & got

# No AssertionCaptures for tsOk (data section omitted)
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("S")
    f.testStarted("t")
    f.testEnded(TestResult(suiteName: "S", testName: "t", status: tsOk)))
  doAssert "data:" notin got, "passing test has no data section"
  doAssert "---" notin got, "passing test has no YAML block"

# Multiple tests: plan count equals actual test-line count
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("Multi")
    for i in 1..5:
      f.testStarted("test " & $i)
      f.testEnded(TestResult(suiteName: "Multi", testName: "test " & $i, status: tsOk)))
  let lines = got.splitLines()
  doAssert lines[1] == "1..5", "plan 1..5: " & lines[1]
  doAssert countTestLines(got) == 5, "5 tests = 5 test lines"
  doAssert "ok 1 - Multi: test 1" in got, "first test line"
  doAssert "ok 5 - Multi: test 5" in got, "last test line"

# Mixed pass/fail/skip: plan count matches, all types present
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("Mixed")
    f.testStarted("p"); f.testEnded(TestResult(suiteName: "Mixed", testName: "p", status: tsOk))
    f.testStarted("f"); f.testEnded(TestResult(suiteName: "Mixed", testName: "f", status: tsFailed, message: "boom"))
    f.testStarted("s"); f.testEnded(TestResult(suiteName: "Mixed", testName: "s", status: tsSkipped, message: "later")))
  let lines = got.splitLines()
  doAssert lines[1] == "1..3", "plan 1..3 for mixed: " & lines[1]
  doAssert countTestLines(got) == 3, "3 results = 3 test lines"
  doAssert "ok 1 - Mixed: p" in got, "pass line"
  doAssert "not ok 2 - Mixed: f" in got, "fail line"
  doAssert "ok 3 - Mixed: s # SKIP later" in got, "skip line"

# YAML single-quote escaping: apostrophe in message doubled
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("Q")
    f.testStarted("q")
    f.testEnded(TestResult(suiteName: "Q", testName: "q",
        status: tsFailed, message: "it's a test")))
  doAssert "'it''s a test'" in got, "apostrophe escaped: " & got

# Plan line is immediately after TAP version header (sequential numbering)
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("S")
    f.testStarted("t1"); f.testEnded(TestResult(suiteName: "S", testName: "t1", status: tsOk))
    f.testStarted("t2"); f.testEnded(TestResult(suiteName: "S", testName: "t2", status: tsOk)))
  let lines = got.splitLines()
  doAssert lines[0] == "TAP version 13", "line 0: " & lines[0]
  doAssert lines[1] == "1..2", "line 1: " & lines[1]
  doAssert lines[2] == "ok 1 - S: t1", "line 2: " & lines[2]
  doAssert lines[3] == "ok 2 - S: t2", "line 3: " & lines[3]

# Multi-line message: YAML block scalar, no output line at column 0 between --- and ...
block:
  let multiMsg = "Check failed: x == 2\nx was 1\nexpected 2"
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("M")
    f.testStarted("multiline")
    f.testEnded(TestResult(suiteName: "M", testName: "multiline",
        status: tsFailed, message: multiMsg)))
  # Verify no TAP output line between "  ---" and "  ..." starts at column 0
  var inDiag = false
  for line in got.splitLines():
    if line == "  ---": inDiag = true
    elif line == "  ...": inDiag = false
    elif inDiag:
      doAssert line.len == 0 or line[0] == ' ',
        "YAML continuation line must be indented: " & line
  doAssert "Check failed" in got, "multiline message content: " & got
  doAssert "x was 1" in got, "second line of message: " & got
  doAssert countTestLines(got) == 1, "multiline msg: still one test line"

# Newline in test name: ok/not-ok line must not be split (plan == count)
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.suiteStarted("S")
    f.testStarted("name\nwith newline")
    f.testEnded(TestResult(suiteName: "S", testName: "name\nwith newline", status: tsOk)))
  doAssert countTestLines(got) == 1, "newline in name: count=1 (line not split)"
  for line in got.splitLines():
    if line.startsWith("ok ") or line.startsWith("not ok "):
      doAssert '\n' notin line, "test line must not contain embedded newline"

# Empty suite: label is just testName, no leading ': '
block:
  let got = captureTap(proc(f: TapFormatter) =
    f.testStarted("standalone")
    f.testEnded(TestResult(testName: "standalone", status: tsOk)))
  doAssert "ok 1 - standalone" in got, "no suite prefix: " & got
  doAssert "ok 1 - : standalone" notin got, "no empty suite colon: " & got

echo "all tap formatter tests passed"
