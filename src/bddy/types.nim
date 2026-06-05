## Core types for the bddy BDD framework.

type
  TestStatus* = enum
    ## Outcome of a single test execution.
    ## NOTE: tsOk is ordinal 0; a default-constructed TestResult.status == tsOk.
    ## Every TestResult producer MUST set status explicitly before reporting.
    tsOk       ## passed
    tsFailed   ## assertion failed; exit 1
    tsSkipped  ## skip() called
    tsError    ## unexpected exception raised; exit 1

  AssertionCapture* = object
    ## One captured power-assert sub-expression for diagnostic display.
    source*: string  ## source text of the sub-expression
    value*: string   ## $value at runtime; stringified at capture site (types without $ are guarded)

  TestResult* = object
    ## Aggregate result of running one test case.
    suiteName*: string
    testName*: string
    status*: TestStatus
    durationSec*: float  ## monotonic timing via std/times (seconds)
    message*: string     ## failure message or skip reason
    stackTrace*: string
