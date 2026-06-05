## skip() proc for bddy test skipping (bddy-klb).
import bddy/exceptions

proc skip*(reason = "pending") {.noreturn.} =
  ## Mark the current test as skipped by raising BddySkipError.
  ## Execution stops at the call site; code after skip() is not executed.
  ## The it macro catches BddySkipError before CatchableError and reports tsSkipped.
  raise newException(BddySkipError, reason)
