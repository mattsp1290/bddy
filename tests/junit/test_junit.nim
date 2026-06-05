## Tests for JUnitFormatter (bddy-284).
## Verifies: XML structure, attribute values, XML escaping, buffered counts.
import bddy
import std/strutils
import std/tempfiles
import std/os

proc captureJunit(body: proc(f: JUnitFormatter)): string =
  let (tmpFile, path) = createTempFile("bddy_junit_", ".xml")
  let jf = newJUnitFormatter(tmpFile)
  body(jf)
  jf.runEnded()  # writes XML declaration + testsuites and flushes; does NOT close (caller owns)
  tmpFile.close()
  defer:
    try: removeFile(path) except: discard
  result = readFile(path)

# XML declaration and root element with aggregate attributes
block:
  let got = captureJunit(proc(jf: JUnitFormatter) = discard)
  doAssert got.startsWith("""<?xml version="1.0" encoding="UTF-8"?>"""),
    "expected XML declaration, got: " & got
  doAssert "<testsuites " in got, "expected <testsuites with attrs: " & got
  doAssert """tests="0"""" in got, "testsuites tests=0: " & got
  doAssert "</testsuites>" in got, "expected </testsuites> in: " & got

# Single passing test in a suite
block:
  let got = captureJunit(proc(jf: JUnitFormatter) =
    jf.suiteStarted("My Suite")
    jf.testStarted("passes")
    jf.testEnded(TestResult(suiteName: "My Suite", testName: "passes",
        status: tsOk, durationSec: 0.001))
    jf.suiteEnded())
  doAssert """name="My Suite"""" in got, "suite name attr: " & got
  doAssert """name="passes"""" in got, "test name attr: " & got
  doAssert """tests="1"""" in got, "tests count: " & got
  doAssert """failures="0"""" in got, "failures=0: " & got
  doAssert """errors="0"""" in got, "errors=0: " & got
  doAssert """skipped="0"""" in got, "skipped=0: " & got
  # Passing test has no child elements
  doAssert "<failure" notin got, "no <failure for passing test: " & got
  doAssert "<error" notin got, "no <error for passing test: " & got

# Failing test emits <failure> with message
block:
  let got = captureJunit(proc(jf: JUnitFormatter) =
    jf.suiteStarted("Fail Suite")
    jf.testStarted("failing")
    jf.testEnded(TestResult(suiteName: "Fail Suite", testName: "failing",
        status: tsFailed, message: "x was 5"))
    jf.suiteEnded())
  doAssert """failures="1"""" in got, "failures count: " & got
  doAssert "<failure" in got, "expected <failure> in: " & got
  doAssert "x was 5" in got, "expected message in failure: " & got

# Error test emits <error>
block:
  let got = captureJunit(proc(jf: JUnitFormatter) =
    jf.suiteStarted("Error Suite")
    jf.testStarted("erroring")
    jf.testEnded(TestResult(suiteName: "Error Suite", testName: "erroring",
        status: tsError, message: "NilAccess"))
    jf.suiteEnded())
  doAssert """errors="1"""" in got, "errors count: " & got
  doAssert "<error" in got, "expected <error> in: " & got
  doAssert "NilAccess" in got, "expected message in error: " & got

# Skipped test emits <skipped>
block:
  let got = captureJunit(proc(jf: JUnitFormatter) =
    jf.suiteStarted("Skip Suite")
    jf.testStarted("pending")
    jf.testEnded(TestResult(suiteName: "Skip Suite", testName: "pending",
        status: tsSkipped, message: "pending"))
    jf.suiteEnded())
  doAssert """skipped="1"""" in got, "skipped count: " & got
  doAssert "<skipped" in got, "expected <skipped/> in: " & got

# XML escaping: special chars in name and message
block:
  let got = captureJunit(proc(jf: JUnitFormatter) =
    jf.suiteStarted("Suite <>&\"'")
    jf.testStarted("test <>&")
    jf.testEnded(TestResult(suiteName: "Suite <>&\"'", testName: "test <>&",
        status: tsFailed, message: "a < b & c > d"))
    jf.suiteEnded())
  doAssert "&lt;" in got, "expected &lt; escaping: " & got
  doAssert "&gt;" in got, "expected &gt; escaping: " & got
  doAssert "&amp;" in got, "expected &amp; escaping: " & got
  doAssert "&quot;" in got, "expected &quot; escaping: " & got
  doAssert "&apos;" in got, "expected &apos; escaping: " & got

# Mixed suite: counts are computed per-suite
block:
  let got = captureJunit(proc(jf: JUnitFormatter) =
    jf.suiteStarted("Mixed")
    jf.testStarted("p"); jf.testEnded(TestResult(testName:"p", status:tsOk))
    jf.testStarted("f"); jf.testEnded(TestResult(testName:"f", status:tsFailed, message:"bad"))
    jf.testStarted("s"); jf.testEnded(TestResult(testName:"s", status:tsSkipped))
    jf.suiteEnded())
  doAssert """tests="3"""" in got, "tests=3: " & got
  doAssert """failures="1"""" in got, "failures=1: " & got
  doAssert """skipped="1"""" in got, "skipped=1: " & got

# classname matches suite name
block:
  let got = captureJunit(proc(jf: JUnitFormatter) =
    jf.suiteStarted("ClassSuite")
    jf.testStarted("t"); jf.testEnded(TestResult(testName:"t", status:tsOk))
    jf.suiteEnded())
  doAssert """classname="ClassSuite"""" in got,
    "classname should match suite name: " & got

# Aggregate testsuites attributes from multiple suites
block:
  let got = captureJunit(proc(jf: JUnitFormatter) =
    jf.suiteStarted("Suite A")
    jf.testStarted("a1"); jf.testEnded(TestResult(testName:"a1", status:tsOk))
    jf.testStarted("a2"); jf.testEnded(TestResult(testName:"a2", status:tsFailed, message:"x"))
    jf.suiteEnded()
    jf.suiteStarted("Suite B")
    jf.testStarted("b1"); jf.testEnded(TestResult(testName:"b1", status:tsSkipped))
    jf.suiteEnded())
  # Outer testsuites should aggregate 3 total tests, 1 failure, 1 skip
  let suiteTag = got.substr(got.find("<testsuites"), got.find(">", got.find("<testsuites")))
  doAssert """tests="3"""" in suiteTag, "testsuites tests=3: " & suiteTag
  doAssert """failures="1"""" in suiteTag, "testsuites failures=1: " & suiteTag
  doAssert """skipped="1"""" in suiteTag, "testsuites skipped=1: " & suiteTag

# Control chars in messages are replaced (not left raw, which would be invalid XML 1.0)
block:
  let got = captureJunit(proc(jf: JUnitFormatter) =
    jf.suiteStarted("Ctrl Suite")
    jf.testStarted("ctrl")
    jf.testEnded(TestResult(testName: "ctrl", status: tsFailed,
        message: "bad\x00char\x01here"))
    jf.suiteEnded())
  doAssert "\x00" notin got, "null byte must not appear in XML: " & got
  doAssert "\x01" notin got, "control char 0x01 must not appear in XML: " & got
  doAssert "bad" in got and "char" in got and "here" in got,
    "non-control text should survive: " & got

echo "all junit formatter tests passed"
