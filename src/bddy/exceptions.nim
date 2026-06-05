## bddy exception types.

type BddySkipError* = object of CatchableError
  ## Raised by skip() to signal test skipping.
  ## The it macro must handle this before CatchableError (order-sensitive) to
  ## dispatch tsSkipped instead of tsError — wired when skip() lands in bddy-klb.
