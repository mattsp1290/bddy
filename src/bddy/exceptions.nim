## bddy exception types.

type BddySkipError* = object of CatchableError
  ## Raised by skip() to signal test skipping. Caught by the it macro.
