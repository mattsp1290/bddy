## Console formatter for bddy test output.
## Prints suite/test names with ANSI color (when TTY detected) and
## failure messages in std/unittest check style.
##
## Color policy:
##   -d:bddyColor=auto  → color when stdout isatty (default)
##   -d:bddyColor=on    → always color
##   -d:bddyColor=off   → never color
##
## The stream field defaults to stdout but can be set to stderr (see bddy-afc).
##
## JS backend note: this branch is forward-looking. The bddy framework currently
## cannot compile to JS (runner.nim uses setProgramResult which is unavailable).
## The JS branch is provided for future compatibility once runner.nim is guarded.

import bddy/types
import bddy/runner
import std/strutils

const bddyColor {.strdefine.} = "auto"

when defined(js):
  type ConsoleFormatter* = ref object of OutputFormatter
    ## Console formatter (JS backend — no ANSI color; forward-looking).
    stream*: File

  proc newConsoleFormatter*(stream: File = stdout): ConsoleFormatter =
    ConsoleFormatter(stream: stream)

  method suiteStarted*(f: ConsoleFormatter, suiteName: string) {.gcsafe.} =
    f.stream.writeLine("Suite: " & suiteName)

  method suiteEnded*(f: ConsoleFormatter) {.gcsafe.} =
    f.stream.writeLine("")

  method failureOccurred*(f: ConsoleFormatter, checkpoints: seq[string],
      captures: seq[AssertionCapture], stackTrace: string) {.gcsafe.} =
    for line in checkpoints:
      f.stream.writeLine("    " & line)

  method testEnded*(f: ConsoleFormatter, testResult: TestResult) {.gcsafe.} =
    let marker = case testResult.status
      of tsOk:              "  \xe2\x9c\x93 "
      of tsFailed, tsError: "  \xe2\x9c\x97 "
      of tsSkipped:         "  - "
    f.stream.writeLine(marker & testResult.testName)
    if testResult.status in {tsFailed, tsError} and testResult.message.len > 0:
      for line in testResult.message.splitLines():
        f.stream.writeLine("    " & line)

else:
  import std/terminal

  type ConsoleFormatter* = ref object of OutputFormatter
    ## Console formatter with optional ANSI color and configurable stream.
    colored*: bool
    stream*: File
    pendingCheckpoints: seq[string]

  proc newConsoleFormatter*(stream: File = stdout): ConsoleFormatter =
    ## Color is auto-detected via isatty(stream) unless -d:bddyColor=on|off overrides.
    let colored = case bddyColor
      of "on":  true
      of "off": false
      else:     isatty(stream)
    when defined(windows):
      if colored: enableTrueColors()
    ConsoleFormatter(colored: colored, stream: stream)

  method testStarted*(f: ConsoleFormatter, testName: string) {.gcsafe.} =
    f.pendingCheckpoints = @[]

  method suiteStarted*(f: ConsoleFormatter, suiteName: string) {.gcsafe.} =
    if f.colored:
      f.stream.styledWriteLine(fgCyan, styleBright, "Suite: " & suiteName, resetStyle)
    else:
      f.stream.writeLine("Suite: " & suiteName)

  method suiteEnded*(f: ConsoleFormatter) {.gcsafe.} =
    f.stream.writeLine("")

  method failureOccurred*(f: ConsoleFormatter, checkpoints: seq[string],
      captures: seq[AssertionCapture], stackTrace: string) {.gcsafe.} =
    f.pendingCheckpoints.add(checkpoints)

  method testEnded*(f: ConsoleFormatter, testResult: TestResult) {.gcsafe.} =
    case testResult.status
    of tsOk:
      if f.colored:
        f.stream.styledWriteLine(fgGreen, "  \xe2\x9c\x93 " & testResult.testName, resetStyle)
      else:
        f.stream.writeLine("  \xe2\x9c\x93 " & testResult.testName)
    of tsFailed:
      if f.colored:
        f.stream.styledWriteLine(fgRed, "  \xe2\x9c\x97 " & testResult.testName, resetStyle)
      else:
        f.stream.writeLine("  \xe2\x9c\x97 " & testResult.testName)
      for line in f.pendingCheckpoints:
        f.stream.writeLine("    " & line)
      # Power-assert detail lives in testResult.message (set by the AssertionDefect
      # message in transform.nim). Print each line indented so the check-style
      # format matches std/unittest: "file(line,col): Check failed: expr\nval was X"
      if testResult.message.len > 0:
        for line in testResult.message.splitLines():
          f.stream.writeLine("    " & line)
    of tsError:
      if f.colored:
        f.stream.styledWriteLine(fgRed, "  \xe2\x9c\x97 " & testResult.testName & " [ERROR]",
            resetStyle)
      else:
        f.stream.writeLine("  \xe2\x9c\x97 " & testResult.testName & " [ERROR]")
      for line in f.pendingCheckpoints:
        f.stream.writeLine("    " & line)
      if testResult.message.len > 0:
        for line in testResult.message.splitLines():
          f.stream.writeLine("    " & line)
    of tsSkipped:
      if f.colored:
        f.stream.styledWriteLine(fgYellow, "  - " & testResult.testName, resetStyle)
      else:
        f.stream.writeLine("  - " & testResult.testName)
      if testResult.message.len > 0:
        f.stream.writeLine("    " & testResult.message)
    f.pendingCheckpoints = @[]

proc addConsoleFormatter*(stream: File = stdout) =
  ## Register a new ConsoleFormatter with the global formatter registry.
  ## NOTE: bddy.nim auto-registers one at import time (unless -d:bddyTap).
  ## Call resetOutputFormatters() first, or you will get double output.
  addOutputFormatter(newConsoleFormatter(stream))
