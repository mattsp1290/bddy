## JUnit XML formatter for bddy test output (bddy-284).
##
## Architecture: BUFFERED — buffer all TestResult objects per suite in memory;
## write the <testsuite> element with correct counts only at suiteEnded.
## Write </testsuites> at runEnded.
##
## Activated via:
##   -d:bddyJunit:/path/to/output.xml   (opens file at startup, closes at runEnded)
##   newJUnitFormatter(stream)           (programmable)
##
## JS backend: not supported (file I/O depends on C runtime). Guard below.

when defined(js):
  {.warning: "JUnit XML formatter is not available on the JS backend".}
else:

  import bddy/types
  import bddy/runner
  import std/strutils
  import std/times

  type
    JUnitTestResult = object
      result: TestResult
      checkpoints: seq[string]

    JUnitSuite = object
      name: string
      results: seq[JUnitTestResult]
      startTime: DateTime

    JUnitFormatter* = ref object of OutputFormatter
      ## Buffered JUnit XML formatter. Buffer all results per suite;
      ## write <testsuite> at suiteEnded once counts are known.
      stream*: File
      currentSuite: JUnitSuite
      pendingCheckpoints: seq[string]
      suiteCount: int
      totalTests: int
      totalFailures: int
      totalErrors: int
      totalSkipped: int

  proc xmlEscape(s: string): string =
    ## Escape <, >, &, ", ' for XML attribute and text content.
    result = newStringOfCap(s.len + 10)
    for ch in s:
      case ch
      of '<': result.add("&lt;")
      of '>': result.add("&gt;")
      of '&': result.add("&amp;")
      of '"': result.add("&quot;")
      of '\'': result.add("&apos;")
      else: result.add(ch)

  proc fmtTime(sec: float): string =
    ## Format duration in seconds to 5 decimal places for JUnit.
    formatFloat(sec, ffDecimal, 5)

  proc fmtIso8601(dt: DateTime): string =
    ## Format a DateTime as ISO-8601 UTC for the timestamp attribute.
    dt.format("yyyy-MM-dd'T'HH:mm:ss") & "Z"

  proc newJUnitFormatter*(stream: File): JUnitFormatter =
    ## Create a JUnit XML formatter writing to `stream`.
    ## Writes the XML declaration and <testsuites> opening tag immediately.
    result = JUnitFormatter(stream: stream)
    stream.writeLine("""<?xml version="1.0" encoding="UTF-8"?>""")
    stream.writeLine("<testsuites>")

  method suiteStarted*(f: JUnitFormatter, suiteName: string) {.gcsafe.} =
    f.currentSuite = JUnitSuite(name: suiteName, startTime: now().utc)

  method testStarted*(f: JUnitFormatter, testName: string) {.gcsafe.} =
    f.pendingCheckpoints = @[]

  method failureOccurred*(f: JUnitFormatter, checkpoints: seq[string],
      captures: seq[AssertionCapture], stackTrace: string) {.gcsafe.} =
    f.pendingCheckpoints.add(checkpoints)

  method testEnded*(f: JUnitFormatter, testResult: TestResult) {.gcsafe.} =
    f.currentSuite.results.add(JUnitTestResult(
      result: testResult,
      checkpoints: f.pendingCheckpoints))
    f.pendingCheckpoints = @[]
    f.totalTests += 1
    case testResult.status
    of tsFailed:  f.totalFailures += 1
    of tsError:   f.totalErrors += 1
    of tsSkipped: f.totalSkipped += 1
    of tsOk: discard

  method suiteEnded*(f: JUnitFormatter) {.gcsafe.} =
    ## Flush buffered results for the current suite.
    let s = f.currentSuite
    var tests = 0; var failures = 0; var errors = 0; var skipped = 0
    var totalSec = 0.0
    for jr in s.results:
      tests += 1
      totalSec += jr.result.durationSec
      case jr.result.status
      of tsFailed:  failures += 1
      of tsError:   errors += 1
      of tsSkipped: skipped += 1
      of tsOk: discard

    f.suiteCount += 1
    let cn = xmlEscape(s.name)
    f.stream.writeLine(
      "  <testsuite name=\"" & cn & "\" classname=\"" & cn & "\"" &
      " tests=\"" & $tests & "\"" &
      " failures=\"" & $failures & "\"" &
      " errors=\"" & $errors & "\"" &
      " skipped=\"" & $skipped & "\"" &
      " time=\"" & fmtTime(totalSec) & "\"" &
      " timestamp=\"" & fmtIso8601(s.startTime) & "\">")

    for jr in s.results:
      let r = jr.result
      let tcName = xmlEscape(r.testName)
      f.stream.writeLine(
        "    <testcase name=\"" & tcName & "\" classname=\"" & cn & "\"" &
        " time=\"" & fmtTime(r.durationSec) & "\">")

      case r.status
      of tsOk:
        discard
      of tsSkipped:
        let reason = if r.message.len > 0: xmlEscape(r.message) else: "skipped"
        f.stream.writeLine("      <skipped message=\"" & reason & "\"/>")
      of tsFailed:
        let detail = xmlEscape(r.message & (
          if jr.checkpoints.len > 0: "\n" & jr.checkpoints.join("\n") else: ""))
        f.stream.writeLine("      <failure message=\"" & xmlEscape(r.message) & "\">" &
            detail & "</failure>")
      of tsError:
        let detail = xmlEscape(r.message & (
          if jr.checkpoints.len > 0: "\n" & jr.checkpoints.join("\n") else: ""))
        f.stream.writeLine("      <error message=\"" & xmlEscape(r.message) & "\">" &
            detail & "</error>")

      f.stream.writeLine("    </testcase>")
    f.stream.writeLine("  </testsuite>")
    f.currentSuite = JUnitSuite()  # reset for next suite

  method runEnded*(f: JUnitFormatter) {.gcsafe.} =
    f.stream.writeLine("</testsuites>")
    f.stream.flushFile()

  # Compile-time activation via -d:bddyJunit=/path/to/output.xml
  const bddyJunit {.strdefine.} = ""
  when bddyJunit != "":
    var bddyJunitFile: File
    if not bddyJunitFile.open(bddyJunit, fmWrite):
      quit("bddy: cannot open JUnit output file: " & bddyJunit, 1)
    addOutputFormatter(newJUnitFormatter(bddyJunitFile))
