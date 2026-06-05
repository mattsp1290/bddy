## Bootstrap structural tests for power-assert transformer.
## All checks run at compile time (static:) — no runtime state needed.
##
## Tests that transformThenBody produces the right NimNode structure:
##   - genSym let presence/absence for literal vs non-literal operands
##   - bddyCaughtExc seam ident for thrown/notThrown (not a genSym)
##   - pass-through of var/discard/other non-assertion statements
##   - "Check failed:" format in the generated raise message
import macros
import std/strutils
import bddy/transform

macro inspectTransform(body: untyped): string =
  ## Returns repr(transformThenBody(body)) as a compile-time string.
  let stmtList = if body.kind == nnkStmtList: body
                 else: newTree(nnkStmtList, body)
  newLit(repr(transformThenBody(stmtList)))

# 1. LHS non-literal, RHS literal (1): one LHS let, no RHS let (skipped)
const chk1 = inspectTransform:
  map.len == 1
static:
  doAssert "bddyLhs" in chk1,
    "LHS let expected for non-literal map.len:\n" & chk1
  doAssert "bddyRhs" notin chk1,
    "RHS let NOT expected for literal 1 (skip noise):\n" & chk1
  doAssert "Check failed:" in chk1,
    "Check failed: must appear in failure message:\n" & chk1
  doAssert "was " in chk1,
    "'was ' must appear in LHS was-line:\n" & chk1
echo "1. map.len == 1: LHS-only capture, no RHS literal noise: OK"

# 2. Both non-literal: two genSym lets (LHS and RHS)
const chk2 = inspectTransform:
  map.len == m2.len
static:
  doAssert "bddyLhs" in chk2,
    "LHS let expected for non-literal map.len:\n" & chk2
  doAssert "bddyRhs" in chk2,
    "RHS let expected for non-literal m2.len:\n" & chk2
echo "2. map.len == m2.len: both LHS and RHS captures: OK"

# 3. Non-comparison infix (and) → wrapBoolAssertion, no LHS/RHS capture
# Short-circuit semantics preserved: the whole expr is not pre-evaluated.
const chk3 = inspectTransform:
  x != nil and x.f == 1
static:
  doAssert "bddyLhs" notin chk3,
    "No LHS capture for non-comparison infix (and):\n" & chk3
  doAssert "bddyRhs" notin chk3,
    "No RHS capture for non-comparison infix (and):\n" & chk3
  doAssert "Check failed:" in chk3,
    "Check failed: must appear even for bool assertion:\n" & chk3
echo "3. x != nil and x.f == 1: wrapBoolAssertion, no capture: OK"

# 4. var declaration: passes through untouched (no wrapping)
const chk4 = inspectTransform:
  var x: int = 5
static:
  doAssert "var" in chk4,
    "var keyword expected in pass-through:\n" & chk4
  doAssert "bddyLhs" notin chk4,
    "No capture in var declaration:\n" & chk4
echo "4. var declaration: pass-through: OK"

# 5. discard statement: passes through untouched
const chk5 = inspectTransform:
  discard someCall()
static:
  doAssert "discard" in chk5,
    "discard keyword expected in pass-through:\n" & chk5
  doAssert "bddyLhs" notin chk5,
    "No capture in discard:\n" & chk5
echo "5. discard statement: pass-through: OK"

# 6. thrown(T): uses fixed seam ident bddyCaughtExc, not a genSym
# Ordering: must be special-cased before generic nnkCall → wrapBoolAssertion.
const chk6 = inspectTransform:
  thrown(KeyError)
static:
  doAssert "bddyCaughtExc" in chk6,
    "thrown must use fixed bddyCaughtExc seam ident:\n" & chk6
  doAssert "bddyLhs" notin chk6,
    "thrown must not use LHS/RHS capture:\n" & chk6
  doAssert "Check failed:" in chk6,
    "Check failed: must appear in thrown message:\n" & chk6
echo "6. thrown(KeyError): bddyCaughtExc seam, no LHS/RHS capture: OK"

# 7. notThrown(T): same seam contract as thrown
const chk7 = inspectTransform:
  notThrown(KeyError)
static:
  doAssert "bddyCaughtExc" in chk7,
    "notThrown must use bddyCaughtExc seam:\n" & chk7
  doAssert "bddyLhs" notin chk7,
    "notThrown must not use LHS/RHS capture:\n" & chk7
echo "7. notThrown(KeyError): bddyCaughtExc seam: OK"

# 8. is/isnot: routes to wrapBoolAssertion (RHS is a type, not a value)
# Expect: no LHS/RHS capture; Check failed: in message.
const chk8 = inspectTransform:
  x is string
static:
  doAssert "bddyLhs" notin chk8,
    "No LHS capture for is (RHS is a type):\n" & chk8
  doAssert "bddyRhs" notin chk8,
    "No RHS capture for is (RHS is a type):\n" & chk8
  doAssert "Check failed:" in chk8,
    "Check failed: must appear in is message:\n" & chk8
echo "8. x is string: wrapBoolAssertion (no capture): OK"

echo "all power-assert bootstrap structural checks passed"
