## JUnit XML formatter for bddy test output (bddy-284).
##
## Architecture: FULLY BUFFERED — buffer all suite XML as strings in memory;
## write the <testsuites> open tag with correct aggregate counts only at runEnded.
##
## Activated via:
##   -d:bddyJunit:/path/to/output.xml   (opens file, closes at runEnded)
##   newJUnitFormatter(stream)           (programmable; caller owns the stream)
##
## JS backend: not supported (C runtime file I/O required).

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
      ## Buffered JUnit XML formatter. Buffer all suites, write everything at runEnded.
      stream*: File
      ownsStream: bool              # true only on the -d:bddyJunit path
      currentSuite: JUnitSuite
      pendingCheckpoints: seq[string]
      bufferedSuites: seq[string]   # accumulated suite XML strings
      totalTests: int
      totalFailures: int
      totalErrors: int
      totalSkipped: int
      totalTimeSec: float

  proc xmlEscape(s: string): string =
    ## Escape XML 1.0 special chars and strip forbidden control characters.
    ## XML 1.0 permits: tab (#x9), LF (#xA), CR (#xD), and #x20+.
    ## All other C0 controls are illegal (numeric refs are also forbidden) → replaced with '?'.
    result = newStringOfCap(s.len + 10)
    for ch in s:
      case ch
      of '<':  result.add("&lt;")
      of '>':  result.add("&gt;")
      of '&':  result.add("&amp;")
      of '"':  result.add("&quot;")
      of '\'': result.add("&apos;")
      else:
        if ch < ' ' and ch notin {'\t', '\n', '\r'}:
          result.add('?')  # strip XML-forbidden control chars
        else:
          result.add(ch)

  proc fmtTime(sec: float): string =
    formatFloat(sec, ffDecimal, 5)

  proc fmtIso8601(dt: DateTime): string =
    dt.format("yyyy-MM-dd'T'HH:mm:ss") & "Z"

  proc newJUnitFormatter*(stream: File, ownsStream = false): JUnitFormatter =
    ## Create a JUnit XML formatter writing to `stream`.
    ## The XML declaration and <testsuites> tag are written at runEnded,
    ## once aggregate counts are known.
    JUnitFormatter(stream: stream, ownsStream: ownsStream)

  method suiteStarted*(f: JUnitFormatter, suiteName: string) {.gcsafe.} =
    f.currentSuite = JUnitSuite(name: suiteName, startTime: now().utc)

  method testStarted*(f: JUnitFormatter, testName: string) {.gcsafe.} =
    f.pendingCheckpoints = @[]

  method failureOccurred*(f: JUnitFormatter, checkpoints: seq[string],
      captures: seq[AssertionCapture], stackTrace: string) {.gcsafe.} =
    # captures intentionally unused here: <system-out> wiring tracked in a follow-up bead
    f.pendingCheckpoints.add(checkpoints)

  method testEnded*(f: JUnitFormatter, testResult: TestResult) {.gcsafe.} =
    f.currentSuite.results.add(JUnitTestResult(
      result: testResult,
      checkpoints: f.pendingCheckpoints))
    f.pendingCheckpoints = @[]
    f.totalTests += 1
    f.totalTimeSec += testResult.durationSec
    case testResult.status
    of tsFailed:  f.totalFailures += 1
    of tsError:   f.totalErrors += 1
    of tsSkipped: f.totalSkipped += 1
    of tsOk: discard

  method suiteEnded*(f: JUnitFormatter) {.gcsafe.} =
    ## Build suite XML string and buffer it. Counts and time are known now.
    let s = f.currentSuite
    var tests = 0; var failures = 0; var errors = 0; var skipped = 0; var suiteSec = 0.0
    for jr in s.results:
      tests += 1; suiteSec += jr.result.durationSec
      case jr.result.status
      of tsFailed:  failures += 1
      of tsError:   errors += 1
      of tsSkipped: skipped += 1
      of tsOk: discard

    let cn = xmlEscape(s.name)
    var buf = ""
    buf.add("  <testsuite name=\"" & cn & "\" classname=\"" & cn & "\"" &
            " tests=\"" & $tests & "\"" &
            " failures=\"" & $failures & "\"" &
            " errors=\"" & $errors & "\"" &
            " skipped=\"" & $skipped & "\"" &
            " time=\"" & fmtTime(suiteSec) & "\"" &
            " timestamp=\"" & fmtIso8601(s.startTime) & "\">\n")

    for jr in s.results:
      let r = jr.result
      let tcName = xmlEscape(r.testName)
      buf.add("    <testcase name=\"" & tcName & "\" classname=\"" & cn & "\"" &
              " time=\"" & fmtTime(r.durationSec) & "\">")

      case r.status
      of tsOk:
        buf.add("\n")
      of tsSkipped:
        let reason = if r.message.len > 0: xmlEscape(r.message) else: "skipped"
        buf.add("\n      <skipped message=\"" & reason & "\"/>\n")
      of tsFailed:
        let msgAttr = xmlEscape(r.message)
        let body = xmlEscape(
          r.message & (if jr.checkpoints.len > 0: "\n" & jr.checkpoints.join("\n") else: ""))
        buf.add("\n      <failure message=\"" & msgAttr & "\">" & body & "</failure>\n")
      of tsError:
        let msgAttr = xmlEscape(r.message)
        let body = xmlEscape(
          r.message & (if jr.checkpoints.len > 0: "\n" & jr.checkpoints.join("\n") else: ""))
        buf.add("\n      <error message=\"" & msgAttr & "\">" & body & "</error>\n")

      buf.add("    </testcase>\n")
    buf.add("  </testsuite>\n")
    f.bufferedSuites.add(buf)
    f.currentSuite = JUnitSuite()

  method runEnded*(f: JUnitFormatter) {.gcsafe.} =
    ## Write the complete JUnit XML document now that all counts are known.
    f.stream.writeLine("""<?xml version="1.0" encoding="UTF-8"?>""")
    f.stream.writeLine(
      "<testsuites tests=\"" & $f.totalTests & "\"" &
      " failures=\"" & $f.totalFailures & "\"" &
      " errors=\"" & $f.totalErrors & "\"" &
      " skipped=\"" & $f.totalSkipped & "\"" &
      " time=\"" & fmtTime(f.totalTimeSec) & "\">")
    for suite in f.bufferedSuites:
      f.stream.write(suite)
    f.stream.writeLine("</testsuites>")
    f.stream.flushFile()
    if f.ownsStream:
      f.stream.close()

  # Compile-time activation via -d:bddyJunit=/path/to/output.xml
  const bddyJunit {.strdefine.} = ""
  when bddyJunit != "":
    var bddyJunitFile: File
    if not bddyJunitFile.open(bddyJunit, fmWrite):
      quit("bddy: cannot open JUnit output file: " & bddyJunit, 1)
    addOutputFormatter(newJUnitFormatter(bddyJunitFile, ownsStream = true))
