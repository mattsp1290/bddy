## bddy-dj2: Power-assert failure format tests.
## Verifies the std/unittest check format:
##   file(line, col): Check failed: <expr>
##   <sub-expr> was <value>   -- one per non-literal captured operand
## Literal operands are skipped ("1 was 1" and "true was true" are noise).
## Coverage: ==, !=, in/notin, is/isnot, bool literals, collection literals,
## wrapBoolAssertion (bare ident / non-comparison infix), passing assertions.
import std/tables
import std/strutils
import bddy/transform

macro checkTransform(body: untyped): untyped =
  result = transformThenBody(body)

# -- Acceptance criterion: LHS non-literal, RHS literal → exactly 2 lines --
block:
  var map = initTable[int, string]()   # empty: map.len == 0
  try:
    checkTransform:
      map.len == 1
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    doAssert lines.len == 2,
      "expected 2 lines (literal RHS skipped), got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: map.len == 1"),
      "bad header: " & lines[0]
    doAssert lines[1] == "map.len was 0",
      "bad was-line: " & lines[1]
  echo "acceptance criterion (map.len == 1, 2 lines): OK"

# -- LHS literal, RHS non-literal: capture RHS only → 2 lines --
block:
  let x = 99
  try:
    checkTransform:
      42 == x
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    doAssert lines.len == 2,
      "expected 2 lines (literal LHS skipped), got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: 42 == x"),
      "bad header: " & lines[0]
    doAssert lines[1] == "x was 99",
      "bad was-line: " & lines[1]
  echo "literal LHS skipped (capture RHS only): OK"

# -- Both non-literal: two was-lines → 3 lines total --
block:
  let a = 3
  let b = 7
  try:
    checkTransform:
      a == b
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    doAssert lines.len == 3,
      "expected 3 lines (both non-literal), got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: a == b"),
      "bad header: " & lines[0]
    doAssert lines[1] == "a was 3", "bad was-line 1: " & lines[1]
    doAssert lines[2] == "b was 7", "bad was-line 2: " & lines[2]
  echo "both non-literal (3 lines): OK"

# -- Both literal: header only → 1 line --
block:
  try:
    checkTransform:
      1 == 2
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    doAssert lines.len == 1,
      "expected 1 line (no was-lines for literals), got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: 1 == 2"),
      "bad header: " & lines[0]
  echo "both literal (1 line, no was-lines): OK"

# -- Passing assertion does not raise --
block:
  var map = initTable[int, string]()
  map[1] = "a"
  checkTransform:
    map.len == 1
  echo "passing assertion does not raise: OK"

# -- != operator: LHS non-literal, RHS literal → 2 lines --
block:
  let x = 5
  try:
    checkTransform:
      x != 5
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    doAssert lines.len == 2,
      "expected 2 lines for !=, got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: x != 5"),
      "bad header: " & lines[0]
    doAssert lines[1] == "x was 5", "bad was-line: " & lines[1]
  echo "!= operator (LHS capture only): OK"

# -- bool literal: true == false → both literal → 1 line (no "true was true" noise) --
block:
  try:
    checkTransform:
      true == false
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    doAssert lines.len == 1,
      "expected 1 line for bool literal comparison (no noise), got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: true == false"),
      "bad header: " & lines[0]
  echo "bool literal (no was-noise): OK"

# -- bool literal on one side: true == flag → 2 lines (skip 'true was true', capture flag) --
block:
  let flag = false
  try:
    checkTransform:
      true == flag
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    doAssert lines.len == 2,
      "expected 2 lines (true is literal, flag is not), got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: true == flag"),
      "bad header: " & lines[0]
    doAssert lines[1] == "flag was false", "bad was-line: " & lines[1]
  echo "bool literal LHS (skip noise, capture RHS): OK"

# -- collection literal haystack: x in [1,2,3] → both literal → 1 line (no collection noise) --
block:
  let x = 42
  try:
    checkTransform:
      x in [1, 2, 3]
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    # x is not a literal, [1,2,3] is a collection literal (nnkBracket) → skip RHS noise
    doAssert lines.len == 2,
      "expected 2 lines (collection literal RHS skipped), got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: x in [1, 2, 3]"),
      "bad header: " & lines[0]
    doAssert lines[1] == "x was 42", "bad was-line: " & lines[1]
  echo "collection literal RHS skipped: OK"

# -- is/isnot: routes to wrapBoolAssertion → header only (type is not a runtime value) --
block:
  let x = 42
  try:
    checkTransform:
      x is string
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    doAssert lines.len == 1,
      "expected 1 line for is assertion (no was-lines), got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: x is string"),
      "bad header: " & lines[0]
  echo "is assertion failing (header only): OK"

# -- wrapBoolAssertion: non-comparison infix (a and b) failing → header only --
block:
  let a = true
  let b = false
  try:
    checkTransform:
      a and b
    doAssert false, "expected AssertionDefect"
  except AssertionDefect as ex:
    let lines = ex.msg.splitLines()
    doAssert lines.len == 1,
      "expected 1 line for bool assertion (no was-lines), got " & $lines.len & ":\n" & ex.msg
    doAssert lines[0].endsWith("): Check failed: a and b"),
      "bad header: " & lines[0]
  echo "wrapBoolAssertion failing (header only): OK"

echo "all dj2 format tests passed"
