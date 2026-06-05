## Bootstrap structural tests for power-assert transformer.
## All checks run at compile time (static:) — no runtime state needed.
##
## Tests that transformThenBody produces the right NimNode structure:
##   - genSym let presence/absence for literal vs non-literal operands
##   - bddyCaughtExc seam ident for thrown/notThrown (not a genSym)
##   - pass-through of var/discard/other non-assertion statements
##   - "Check failed:" and raise/AssertionDefect tokens in generated raise
##   - let e = thrown(T) binding rewrite (nnkLetSection → rewriteThrownExpr)
##   - in/notin: both operands captured as non-literals
##
## genSym names render as bddyLhs_HASH, bddyRhs_HASH in repr().
## Using "bddyLhs_" (with underscore) discriminates value-let from
## stringify helper bddyLhsStr_HASH, which does not contain "bddyLhs_".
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
  doAssert "bddyLhs_" in chk1,
    "LHS let expected for non-literal map.len:\n" & chk1
  doAssert "bddyRhs_" notin chk1,
    "RHS let NOT expected for literal 1 (skip noise):\n" & chk1
  doAssert "Check failed:" in chk1,
    "Check failed: must appear in failure message:\n" & chk1
  doAssert "AssertionDefect" in chk1,
    "AssertionDefect must appear in raise:\n" & chk1
  doAssert "raise" in chk1,
    "raise must appear in failure code:\n" & chk1
  doAssert "was " in chk1,
    "'was ' must appear in LHS was-line:\n" & chk1
echo "1. map.len == 1: LHS-only capture, no RHS literal noise: OK"

# 2. Both non-literal: two genSym lets (LHS and RHS)
const chk2 = inspectTransform:
  map.len == m2.len
static:
  doAssert "bddyLhs_" in chk2,
    "LHS let expected for non-literal map.len:\n" & chk2
  doAssert "bddyRhs_" in chk2,
    "RHS let expected for non-literal m2.len:\n" & chk2
  doAssert "Check failed:" in chk2,
    "Check failed: must appear:\n" & chk2
echo "2. map.len == m2.len: both LHS and RHS captures: OK"

# 3. Non-comparison infix (and) → wrapBoolAssertion, no LHS/RHS capture.
# The whole expr is not pre-evaluated (short-circuit preserved at runtime).
# Note: this is a structural check — runtime short-circuit is not observable here.
const chk3 = inspectTransform:
  x != nil and x.f == 1
static:
  doAssert "bddyLhs_" notin chk3,
    "No LHS capture for non-comparison infix (and):\n" & chk3
  doAssert "bddyRhs_" notin chk3,
    "No RHS capture for non-comparison infix (and):\n" & chk3
  doAssert "Check failed:" in chk3,
    "Check failed: must appear even for bool assertion:\n" & chk3
  doAssert "if not" in chk3,
    "if not wrapper expected in wrapBoolAssertion:\n" & chk3
echo "3. x != nil and x.f == 1: wrapBoolAssertion, no capture: OK"

# 4. var declaration: passes through untouched (no wrapping)
const chk4 = inspectTransform:
  var x: int = 5
static:
  doAssert "var" in chk4,
    "var keyword expected in pass-through:\n" & chk4
  doAssert "bddyLhs_" notin chk4,
    "No capture in var declaration:\n" & chk4
  doAssert "Check failed:" notin chk4,
    "No Check failed: in pass-through:\n" & chk4
echo "4. var declaration: pass-through: OK"

# 5. discard statement: passes through untouched
const chk5 = inspectTransform:
  discard someCall()
static:
  doAssert "discard" in chk5,
    "discard keyword expected in pass-through:\n" & chk5
  doAssert "bddyLhs_" notin chk5,
    "No capture in discard:\n" & chk5
  doAssert "Check failed:" notin chk5,
    "No Check failed: in pass-through:\n" & chk5
echo "5. discard statement: pass-through: OK"

# 6. thrown(T) statement: uses fixed seam ident bddyCaughtExc, not a genSym.
# Ordering: special-cased before generic nnkCall → wrapBoolAssertion.
const chk6 = inspectTransform:
  thrown(KeyError)
static:
  doAssert "bddyCaughtExc" in chk6,
    "thrown must use fixed bddyCaughtExc seam ident:\n" & chk6
  doAssert "bddyLhs_" notin chk6,
    "thrown must not use LHS/RHS capture:\n" & chk6
  doAssert "Check failed:" in chk6,
    "Check failed: must appear in thrown message:\n" & chk6
  doAssert " of " in chk6,
    "of operator must appear in thrown subtype check:\n" & chk6
  doAssert "raise" in chk6,
    "raise must appear in thrown failure code:\n" & chk6
echo "6. thrown(KeyError): bddyCaughtExc seam, no LHS/RHS capture: OK"

# 7. notThrown(T): same seam contract as thrown
const chk7 = inspectTransform:
  notThrown(KeyError)
static:
  doAssert "bddyCaughtExc" in chk7,
    "notThrown must use bddyCaughtExc seam:\n" & chk7
  doAssert "bddyLhs_" notin chk7,
    "notThrown must not use LHS/RHS capture:\n" & chk7
  doAssert " of " in chk7,
    "of operator must appear in notThrown subtype check:\n" & chk7
  doAssert "raise" in chk7,
    "raise must appear in notThrown failure code:\n" & chk7
echo "7. notThrown(KeyError): bddyCaughtExc seam: OK"

# 8. is/isnot: routes to wrapBoolAssertion (RHS is a type expression, not a value).
# No LHS/RHS value capture — capturing a type at runtime makes no sense.
const chk8 = inspectTransform:
  x is string
static:
  doAssert "bddyLhs_" notin chk8,
    "No LHS capture for is (RHS is a type):\n" & chk8
  doAssert "bddyRhs_" notin chk8,
    "No RHS capture for is (RHS is a type):\n" & chk8
  doAssert "Check failed:" in chk8,
    "Check failed: must appear in is message:\n" & chk8
  doAssert "if not" in chk8,
    "if not wrapper expected in is assertion:\n" & chk8
echo "8. x is string: wrapBoolAssertion (no capture): OK"

# 9. let e = thrown(T): nnkLetSection rewrite via transformLetSection.
# This is a BINDING, not a statement-level assertion — produces an if/else expr,
# NOT a raise. The bddyCaughtExc seam appears; no "Check failed:" message.
const chk9 = inspectTransform:
  let e = thrown(KeyError)
static:
  doAssert "bddyCaughtExc" in chk9,
    "let e = thrown must use bddyCaughtExc seam:\n" & chk9
  doAssert "bddyLhs_" notin chk9,
    "let e = thrown must not use LHS/RHS capture:\n" & chk9
  doAssert "Check failed:" notin chk9,
    "let e = thrown is a binding, not a raise-check:\n" & chk9
  doAssert "if" in chk9,
    "if/else expression expected in thrown binding rewrite:\n" & chk9
echo "9. let e = thrown(KeyError): binding rewrite, no raise-check: OK"

# 10. in/notin: both operands non-literal → both LHS and RHS captured.
# Distinct from is/isnot which routes to wrapBoolAssertion.
const chk10 = inspectTransform:
  needle in haystack
static:
  doAssert "bddyLhs_" in chk10,
    "LHS capture expected for non-literal needle:\n" & chk10
  doAssert "bddyRhs_" in chk10,
    "RHS capture expected for non-literal haystack:\n" & chk10
  doAssert "Check failed:" in chk10,
    "Check failed: must appear in in/notin message:\n" & chk10
echo "10. needle in haystack: both LHS/RHS captures (in/notin path): OK"

echo "all power-assert bootstrap structural checks passed"
