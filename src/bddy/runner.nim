## OutputFormatter virtual interface and formatter registry for bddy.

import bddy/types
import std/exitprocs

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
  ## Production caller: bddy-4lp (conductor). No in-library caller yet by design.
  if res.status in {tsFailed, tsError}:
    bddyHadFailure = true
    setProgramResult(QuitFailure)
