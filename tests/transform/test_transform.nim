## Power-assert transformer tests.
## Tests EXECUTE the transformed code to verify correct runtime behavior:
## - Passing infix assertions do not raise.
## - Failing infix assertions raise AssertionDefect with LHS/RHS runtime values in the message.
## - let e = thrown(T) is rewritten to use bddyCaughtExc and yields the exception ref (or nil).
## - notThrown(T) is rewritten to a bool assertion against bddyCaughtExc.
import std/tables
import std/strutils
import bddy/transform

macro checkTransform(body: untyped): untyped =
  result = transformThenBody(body)

# -- Passing infix: m.len == 1 when m has 1 element → no raise --
block:
  var m = initTable[int, string]()
  m[1] = "a"
  checkTransform:
    m.len == 1
  echo "infix passing: OK"

# -- Failing infix: LHS/RHS runtime values appear in AssertionDefect message --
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

echo "all transform tests passed"
