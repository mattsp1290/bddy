## bddy-dj2: Power-assert failure format tests.
## Verifies the std/unittest check format:
##   file(line, col): Check failed: <expr>
##   <sub-expr> was <value>   -- one per non-literal captured operand
## Literal operands are skipped ("1 was 1" is noise, must not appear).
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

echo "all dj2 format tests passed"
