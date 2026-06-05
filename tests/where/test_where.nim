## Tests for where: pipe-table parser (bddy-xj3).
## All structural checks run at compile time (inside macros); the test binary
## just verifies these macros compile successfully and echoes the pass message.
import macros
import std/strutils
import bddy/where

macro checkTable(colCount, rowCount: static[int], headerNames: static[string],
    body: untyped) =
  ## Parse body as a where: table and verify structure at compile time.
  let tbl = parseWhereTable(body)
  if tbl.headers.len != colCount:
    error("expected " & $colCount & " headers, got " & $tbl.headers.len, body)
  if tbl.rows.len != rowCount:
    error("expected " & $rowCount & " data rows, got " & $tbl.rows.len, body)
  let names = headerNames.split(',')
  for i, nm in names:
    let expected = nm.strip()
    if tbl.headers[i] != expected:
      error("header[" & $i & "]: expected '" & expected & "' got '" &
            tbl.headers[i] & "'", body)
  result = newNimNode(nnkDiscardStmt).add(newNilLit())

macro checkCell(row, col: static[int], expectedRepr: static[string], body: untyped) =
  ## Parse body and verify cell repr at compile time.
  let tbl = parseWhereTable(body)
  let got = tbl.rows[row][col].repr
  if got != expectedRepr:
    error("cell[" & $row & "][" & $col & "]: expected repr '" & expectedRepr &
          "' got '" & got & "'", body)
  result = newNimNode(nnkDiscardStmt).add(newNilLit())

# 2-column table with 3 data rows — the bead's done-when criterion
checkTable(2, 3, "a,b"):
  a | b
  1 | 2
  3 | 4
  5 | 6

# 3-column table
checkTable(3, 2, "x,y,expected"):
  x | y | expected
  1 | 2 | 3
  4 | 5 | 9

# Single-column table (no pipe infix)
checkTable(1, 2, "value"):
  value
  42
  99

# Cell value extraction by repr
checkCell(0, 0, "2"):
  n | sq
  2 | 4
  3 | 9

checkCell(1, 1, "9"):
  n | sq
  2 | 4
  3 | 9

checkCell(0, 2, "3"):
  x | y | z
  1 | 2 | 3

# Single-column table with expression cells: ambiguous-infix check is suppressed
# for colCount==1, so `1 + 2` as a data row must compile without error.
checkTable(1, 2, "value"):
  value
  1 + 2
  3 * 4

echo "all where: table parser tests passed"
