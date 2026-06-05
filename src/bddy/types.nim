## Core types for the bddy BDD framework.

type
  TestStatus* = enum
    tsOk, tsFailed, tsSkipped, tsError

  AssertionCapture* = object
    source*: string
    value*: string

  TestResult* = object
    suiteName*, testName*, message*, stackTrace*: string
    status*: TestStatus
    durationSec*: float
