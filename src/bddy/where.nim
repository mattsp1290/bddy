## Parser for the where: pipe-table DSL used in bddy parameterized tests.
##
## Usage:
##   where:
##     a | b | expected
##     1 | 2 | 3
##     4 | 5 | 9
##
## Each row is a Nim AST left-associative nnkInfix('|',...) chain.
## Parsed representation: headers (string seq) and rows (NimNode seq-of-seq).
##
## Error conditions (raised at compile time via macros.error):
##   - Zero data rows after the header row
##   - Column count mismatch in any data row
##   - Non-pipe top-level infix without parentheses (operator precedence trap)

import macros

type
  WhereTable* = object
    ## Parsed where: table. headers = column names; rows = per-data-row cells.
    headers*: seq[string]
    rows*: seq[seq[NimNode]]

proc flattenPipeRow(node: NimNode): seq[NimNode] =
  ## Recursively flatten a left-associative `|` infix chain into a cell list.
  ## Given `(a | b) | c`, returns @[a, b, c].
  if node.kind == nnkInfix and node[0].kind == nnkIdent and node[0].strVal == "|":
    result = flattenPipeRow(node[1])
    result.add(node[2])
  else:
    result = @[node]

proc cellHasAmbiguousInfix(node: NimNode): bool =
  ## Returns true when a cell contains a non-pipe top-level infix operator
  ## without parentheses — a sign of operator precedence confusion.
  ## e.g. `a + b | c` parses as `a + (b | c)` or `(a + b) | c` depending
  ## on operator precedences; the user likely wanted `(a + b)` as a cell.
  node.kind == nnkInfix and
    (node[0].kind != nnkIdent or node[0].strVal != "|")

proc parseWhereTable*(body: NimNode): WhereTable =
  ## Parse a where: block body (nnkStmtList of rows) into a WhereTable.
  ## `body` is the argument passed after the `where:` label in the it macro.
  if body.kind != nnkStmtList or body.len == 0:
    error("where: block must contain at least a header row", body)

  # Extract header row (first child)
  let headerNode = body[0]
  let headerCells = flattenPipeRow(headerNode)
  for cell in headerCells:
    if cell.kind notin {nnkIdent, nnkSym}:
      error("where: header cells must be identifiers, got: " & cell.repr, cell)
    result.headers.add(cell.strVal)

  let colCount = result.headers.len

  # Extract data rows
  for i in 1 ..< body.len:
    let rowNode = body[i]
    let cells = flattenPipeRow(rowNode)

    # Warn on non-pipe top-level infix in any cell
    for cell in cells:
      if cellHasAmbiguousInfix(cell):
        warning("where: cell contains a non-pipe infix operator without parens — " &
                "add parens to clarify precedence: " & cell.repr, cell)

    if cells.len != colCount:
      error("where: row " & $i & " has " & $cells.len & " columns, expected " &
            $colCount, rowNode)

    result.rows.add(cells)

  if result.rows.len == 0:
    error("where: table has no data rows (only a header was found)", body)
