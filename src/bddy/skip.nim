## skip() proc for bddy test skipping (bddy-klb).
import bddy/exceptions

proc skip*(reason = "pending") =
  ## Mark the current test as skipped by raising BddySkipError.
  ## Execution stops at the call site; code after skip() is not executed.
  ## The it macro catches BddySkipError before CatchableError and reports tsSkipped.
  ##
  ## Placement rules:
  ## - Works as a bare statement inside it: or xit: (both skip() and skip("reason")).
  ## - Works inside given: at any position.
  ## - Do NOT use inside then:/verify:/assert: — the power-assert transformer
  ##   wraps calls as bool assertions; skip() returns void and causes a type error.
  ## - Do NOT use inside act: — use given: instead to avoid swallowing the skip.
  raise newException(BddySkipError, reason)
