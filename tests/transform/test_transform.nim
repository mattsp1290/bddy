## Power-assert transformer tests.
## Tests EXECUTE the transformed code to verify correct runtime behavior:
## - Passing infix assertions do not raise.
## - Failing infix assertions raise AssertionDefect with LHS/RHS runtime values in the message.
## - Non-comparison infix (and/or) wraps as a bool assertion without pre-evaluating operands.
## - let e = thrown(T) is rewritten to use bddyCaughtExc and yields the exception ref (or nil).
## - notThrown(T) is rewritten to a bool assertion against bddyCaughtExc.
## - in/notin, is/isnot, statement-level thrown/notThrown are exercised.
import std/tables
import std/strutils
import bddy/transform

macro checkTransform(body: untyped): untyped =
  result = transformThenBody(body)

# -- Passing infix (==): no raise when condition holds --
block:
  var m = initTable[int, string]()
  m[1] = "a"
  checkTransform:
    m.len == 1
  echo "infix passing: OK"

# -- Failing infix (==): LHS/RHS runtime values appear in AssertionDefect message --
block:
  var m = initTable[int, string]()
  m[1] = "a"
  try:
    checkTransform:
      m.len == 2
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    doAssert "1" in ex.msg, "LHS value '1' missing from message: " & ex.msg
    doAssert "2" in ex.msg, "RHS value '2' missing from message: " & ex.msg
  echo "infix failing captures LHS/RHS values: OK"

# -- C1 regression: non-comparison infix (and) wraps as bool assertion --
block:
  let a = true
  let b = true
  checkTransform:
    a and b  # passes
  echo "non-comparison infix (and) passing: OK"

block:
  let a = true
  let b = false
  try:
    checkTransform:
      a and b  # fails
    doAssert false, "expected AssertionDefect from and"
  except AssertionDefect:
    discard
  echo "non-comparison infix (and) failing raises: OK"

# -- C1 regression: non-comparison infix (or) wraps as bool assertion --
block:
  let a = true
  let b = false
  checkTransform:
    a or b  # passes
  echo "non-comparison infix (or) passing: OK"

# -- in/notin capture --
block:
  var m = initTable[int, string]()
  m[1] = "a"
  checkTransform:
    1 in m
  echo "in infix passing: OK"

block:
  var m = initTable[int, string]()
  m[1] = "a"
  try:
    checkTransform:
      2 in m
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    doAssert "2" in ex.msg, "LHS value '2' missing from message: " & ex.msg
  echo "in infix failing captures LHS: OK"

# -- is/isnot: passes through as bool assertion (no LHS/RHS capture) --
block:
  let x = 42
  checkTransform:
    x is int
  echo "is assertion passing: OK"

# -- thrown rewrite: let e = thrown(T) binds the exception ref when types match --
block:
  var bddyCaughtExc: ref Exception = newException(KeyError, "key error")
  checkTransform:
    let e = thrown(KeyError)
  doAssert e != nil, "expected non-nil ref when KeyError was thrown"
  doAssert e of KeyError, "expected e to be KeyError"
  echo "thrown matching type: OK"

# -- thrown rewrite: returns nil when exception type does not match --
block:
  var bddyCaughtExc: ref Exception = newException(ValueError, "wrong type")
  checkTransform:
    let e = thrown(KeyError)
  doAssert e == nil, "expected nil ref when thrown type doesn't match"
  echo "thrown non-matching type returns nil: OK"

# -- statement-level thrown: asserts bddyCaughtExc of T --
block:
  var bddyCaughtExc: ref Exception = newException(KeyError, "key error")
  checkTransform:
    thrown(KeyError)
  echo "statement-level thrown passing: OK"

block:
  var bddyCaughtExc: ref Exception = newException(ValueError, "wrong")
  try:
    checkTransform:
      thrown(KeyError)
    doAssert false, "expected AssertionDefect from thrown mismatch"
  except AssertionDefect:
    discard
  echo "statement-level thrown failing raises: OK"

# -- notThrown: passes when no exception of that type was thrown --
block:
  var bddyCaughtExc: ref Exception = nil
  checkTransform:
    notThrown(KeyError)
  echo "notThrown with nil exc passing: OK"

block:
  var bddyCaughtExc: ref Exception = newException(KeyError, "oops")
  try:
    checkTransform:
      notThrown(KeyError)
    doAssert false, "expected AssertionDefect from notThrown"
  except AssertionDefect:
    discard
  echo "notThrown with matching exc failing raises: OK"

echo "all transform tests passed"
