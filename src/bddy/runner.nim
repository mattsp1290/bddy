## OutputFormatter virtual interface and formatter registry for bddy.

import bddy/types
import std/exitprocs
import std/monotimes
import std/times  # Duration arithmetic (inNanoseconds) used by MonoTime subtraction

type
  OutputFormatter* = ref object of RootObj
    ## Base type for all bddy output formatters. Subclass and override
    ## the virtual methods to implement custom output.

method suiteStarted*(f: OutputFormatter, suiteName: string) {.base, gcsafe.} =
  ## Called when a describe/suite block begins.
  discard

method testStarted*(f: OutputFormatter, testName: string) {.base, gcsafe.} =
  ## Called when an it/test block begins.
  discard

method failureOccurred*(f: OutputFormatter, checkpoints: seq[string],
    captures: seq[AssertionCapture], stackTrace: string) {.base, gcsafe.} =
  ## Called on assertion failure. checkpoints: human-readable lines for
  ## console; captures: structured data for TAP YAML / JUnit system-out.
  discard

method testEnded*(f: OutputFormatter, testResult: TestResult) {.base, gcsafe.} =
  ## Called when an it/test block completes (pass, fail, skip, or error).
  discard

method suiteEnded*(f: OutputFormatter) {.base, gcsafe.} =
  ## Called when a describe/suite block ends.
  discard

method runEnded*(f: OutputFormatter) {.base, gcsafe.} =
  ## Called once after all suites complete. Flush buffered output here.
  ## (stdlib omits this; bddy adds it for buffered formatters like JUnit/TAP.)
  discard

var outputFormatters {.threadvar.}: seq[OutputFormatter]

proc addOutputFormatter*(f: OutputFormatter) =
  ## Register a formatter to receive test lifecycle events.
  ## The registry is thread-local: register on the same thread that runs tests.
  ## Duplicate adds are allowed; the same formatter will receive each event twice.
  ## Passing nil is a no-op.
  if f == nil: return
  outputFormatters.add(f)

proc delOutputFormatter*(f: OutputFormatter) =
  ## Deregister a previously added formatter (preserves registration order).
  for i in 0 ..< outputFormatters.len:
    if outputFormatters[i] == f:
      outputFormatters.delete(i)
      return

proc resetOutputFormatters*() =
  ## Remove all registered formatters.
  outputFormatters.setLen(0)

proc outputFormatterCount*(): int =
  ## Returns the number of currently registered formatters.
  ## Used by tests to verify add/remove/reset logic.
  outputFormatters.len

var bddyHadFailure*: bool
  ## True once any TestResult with status tsFailed or tsError has been dispatched.
  ## Process exit code is set eagerly — bddy-4lp reads this to confirm failure state.
  ## Single-writer constraint: notifyTestResult must be called on the test-running thread.
  ## v1 is single-threaded; if the conductor ever goes multi-threaded, make this Atomic[bool].

proc notifyTestResult*(res: TestResult) =
  ## Called by the test conductor after each test ends.
  ## Sets the process exit code eagerly on the first failure or error —
  ## same pattern as std/unittest. Not a method: formatters dispatch separately.
  if res.status in {tsFailed, tsError}:
    bddyHadFailure = true
    setProgramResult(QuitFailure)

# -- Conductor state (thread-local; one active test at a time in v1) --

var conductorSuite {.threadvar.}: string
var conductorSuiteStack {.threadvar.}: seq[string]  # save/restore for nested spec
var conductorTest {.threadvar.}: string
var conductorStartTime {.threadvar.}: MonoTime

# -- Conductor dispatch procs (called by the `it` macro at runtime) --

proc conductorSuiteStarted*(suiteName: string) =
  ## Signals suite start to all registered formatters.
  ## Pushes the prior suite name so conductorSuiteEnded can restore it — this
  ## makes nesting correct: an outer `it` following a nested spec gets the outer
  ## suite name rather than the stale inner name.
  conductorSuiteStack.add(conductorSuite)
  conductorSuite = suiteName
  for f in outputFormatters:
    f.suiteStarted(suiteName)

proc conductorTestStarted*(testName: string) =
  ## Signals test start to all registered formatters and records the start time.
  conductorTest = testName
  conductorStartTime = getMonoTime()
  for f in outputFormatters:
    f.testStarted(testName)

proc conductorFailureOccurred*(checkpoints: seq[string],
    captures: seq[AssertionCapture], stackTrace: string) =
  ## Signals an assertion failure to all registered formatters.
  for f in outputFormatters:
    f.failureOccurred(checkpoints, captures, stackTrace)

proc conductorTestEnded*(status: TestStatus, message = "", stackTrace = "") =
  ## Builds the TestResult (with elapsed time), dispatches to all formatters,
  ## then calls notifyTestResult to set the process exit code on failure.
  ## Call ordering: must follow a conductorTestStarted call on the same thread
  ## (conductorStartTime is undefined until set by conductorTestStarted).
  let dur = (getMonoTime() - conductorStartTime).inNanoseconds.float / 1_000_000_000.0
  let res = TestResult(
    suiteName: conductorSuite,
    testName: conductorTest,
    status: status,
    durationSec: dur,
    message: message,
    stackTrace: stackTrace)
  for f in outputFormatters:
    f.testEnded(res)
  notifyTestResult(res)

proc conductorSuiteEnded*() =
  ## Signals suite end to all registered formatters and restores the prior suite name.
  for f in outputFormatters:
    f.suiteEnded()
  if conductorSuiteStack.len > 0:
    conductorSuite = conductorSuiteStack.pop()

proc bddyAtExit() =
  ## Exit hook: calls runEnded on all formatters (flushes JUnit/TAP buffers).
  ## Belt-and-suspenders: re-sets the exit code if bddyHadFailure is true,
  ## covering any path that bypasses the eager set in notifyTestResult.
  ## Threading constraint: atexit runs on the main thread; formatters MUST be
  ## registered on the main thread (same as the test-running thread in v1).
  ## If the conductor ever goes multi-threaded, flush must be moved to the conductor.
  for f in outputFormatters:
    f.runEnded()
  if bddyHadFailure:
    setProgramResult(QuitFailure)

addExitProc(bddyAtExit)
