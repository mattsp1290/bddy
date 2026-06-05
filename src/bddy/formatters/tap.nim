## TAP 13 formatter for bddy test output (bddy-esc).
##
## Architecture: FULLY BUFFERED — TAP plan line '1..N' requires total count up front.
## Buffer all test lines; emit version header, plan line, and lines at runEnded.
##
## Activated via:
##   newTapFormatter(stream)   (programmable; caller owns the stream)
##   -d:bddyTap                (auto-registers to stdout)
##
## Console/TAP stdout conflict: bddy.nim auto-registers ConsoleFormatter unless
## -d:bddyTap is set (a `when not defined(bddyTap)` guard in bddy.nim).
## So with only -d:bddyTap the sole output is pure TAP 13.
## When both formatters are active, redirect ConsoleFormatter.stream to stderr
## (the field is public for this purpose).
##
## JS backend: not supported (no file I/O).

when defined(js):
  {.warning: "TAP formatter not supported on JS backend".}
else:

  import bddy/types
  import bddy/runner
  import std/strutils

  type
    TapEntry = object
      line: string        ## "ok N - ..." or "not ok N - ..."
      diagnostic: string  ## YAML diagnostic block, or "" if none

    TapFormatter* = ref object of OutputFormatter
      ## Buffered TAP 13 formatter. All output is withheld until runEnded.
      stream*: File
      entries: seq[TapEntry]
      pendingCaptures: seq[AssertionCapture]
      currentSuite: string

  proc tapQuote(s: string): string =
    ## Single-quote a YAML string value, doubling interior single quotes.
    "'" & s.replace("'", "''") & "'"

  proc sanitizeLine(s: string): string =
    ## Replace control chars that would break a single TAP output line.
    for c in s:
      if c in {'\n', '\r', '\t'}: result.add(' ')
      else: result.add(c)

  proc tapYamlMessage(msg: string): string =
    ## Emit the YAML message field. Uses block literal (|-) for multi-line values
    ## so continuation lines are properly indented and never land at column 0.
    if '\n' in msg:
      result = "  message: |-\n"
      for line in msg.splitLines():
        result.add("    " & line & "\n")
    else:
      result = "  message: " & tapQuote(msg) & "\n"

  proc newTapFormatter*(stream: File = stdout): TapFormatter =
    ## Create a TapFormatter writing to stream. Caller owns the stream.
    TapFormatter(stream: stream)

  method suiteStarted*(f: TapFormatter, suiteName: string) {.gcsafe.} =
    f.currentSuite = suiteName

  method testStarted*(f: TapFormatter, testName: string) {.gcsafe.} =
    f.pendingCaptures = @[]

  method failureOccurred*(f: TapFormatter, checkpoints: seq[string],
      captures: seq[AssertionCapture], stackTrace: string) {.gcsafe.} =
    f.pendingCaptures.add(captures)

  method testEnded*(f: TapFormatter, testResult: TestResult) {.gcsafe.} =
    let n = f.entries.len + 1
    let suitePrefix = if f.currentSuite.len > 0: f.currentSuite & ": " else: ""
    let label = sanitizeLine(suitePrefix & testResult.testName)
    var line: string
    var diag: string

    case testResult.status
    of tsOk:
      line = "ok " & $n & " - " & label
    of tsFailed, tsError:
      line = "not ok " & $n & " - " & label
      var d = "  ---\n"
      d.add(tapYamlMessage(testResult.message))
      d.add("  severity: fail\n")
      if f.pendingCaptures.len > 0:
        d.add("  data:\n")
        d.add("    AssertionCaptures:\n")
        for cap in f.pendingCaptures:
          d.add("      " & tapQuote(sanitizeLine(cap.source)) & ": " &
                tapQuote(sanitizeLine(cap.value)) & "\n")
      d.add("  ...")
      diag = d
    of tsSkipped:
      let reason = if testResult.message.len > 0: sanitizeLine(testResult.message)
                   else: "skipped"
      line = "ok " & $n & " - " & label & " # SKIP " & reason

    f.entries.add(TapEntry(line: line, diagnostic: diag))
    f.pendingCaptures = @[]

  method suiteEnded*(f: TapFormatter) {.gcsafe.} =
    discard

  method runEnded*(f: TapFormatter) {.gcsafe.} =
    ## Emit TAP 13 version header, plan line, and all buffered test lines.
    f.stream.writeLine("TAP version 13")
    f.stream.writeLine("1.." & $f.entries.len)
    for entry in f.entries:
      f.stream.writeLine(entry.line)
      if entry.diagnostic.len > 0:
        f.stream.writeLine(entry.diagnostic)
    f.stream.flushFile()

  proc addTapFormatter*(stream: File = stdout) =
    ## Register a new TapFormatter with the global formatter registry.
    addOutputFormatter(newTapFormatter(stream))

  when defined(bddyTap):
    addOutputFormatter(newTapFormatter(stdout))
