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
## Operator precedence:
##   `|` in Nim is at the *additive* level (same as `+` and `-`), so `a | b + c`
##   parses as `(a | b) + c` — a single cell containing an infix `+`, NOT two cells.
##   Parenthesize any cell that uses a bare operator: `(a + b) | c`.
##   Operators that collapse cells this way include: `+`, `-`, `&`, `==`, `<`, `<=`,
##   `>`, `>=`, `!=`, `and`, `or`, `xor`, and any custom operator at/below additive
##   precedence that appears to the right of a `|`.
##
## Error conditions (raised at compile time via macros.error):
##   - Zero data rows after the header row
##   - Column count mismatch in any data row
##   - Non-pipe top-level infix without parentheses in a multi-column table
##     (operator precedence trap that silently collapses cell boundaries)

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
  ## Returns true when a cell is a non-pipe top-level infix node.
  ## Because `|` sits at the additive precedence level (same as `+`/`-`),
  ## any operator at that level or lower placed *right* of a `|` absorbs it:
  ##   `a | b + c`  →  `(a | b) + c`  →  one cell, not two.
  ## This heuristic detects the resulting infix cell so we can report it.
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

    # For multi-column tables, a non-pipe top-level infix in a cell is an error:
    # the operator absorbs the adjacent `|` and silently collapses cell boundaries.
    # For single-column tables the check is skipped — expression cells are valid there.
    if colCount > 1:
      for cell in cells:
        if cellHasAmbiguousInfix(cell):
          error("where: data row " & $i & " cell contains a non-pipe infix operator " &
                "without parens — parenthesize expression cells: (" & cell.repr & ")", cell)

    if cells.len != colCount:
      error("where: data row " & $i & " has " & $cells.len & " columns, expected " &
            $colCount, rowNode)

    result.rows.add(cells)

  if result.rows.len == 0:
    error("where: table has no data rows (only a header was found)", body)

proc interpolateName*(nameTemplate: string, headers: seq[string],
                       row: seq[NimNode]): string =
  ## Replace `#colName` with cell repr (maximal munch identifier match),
  ## `##` with literal `#`. Unknown `#ident` emits a compile-time warning and
  ## is passed through literally. Longest matching column name wins.
  var i = 0
  while i < nameTemplate.len:
    if nameTemplate[i] == '#':
      if i + 1 < nameTemplate.len and nameTemplate[i+1] == '#':
        result.add('#')
        inc i, 2
        continue
      # Scan maximal identifier: [A-Za-z_][A-Za-z0-9_]*
      var j = i + 1
      if j < nameTemplate.len and
          (nameTemplate[j] in {'a'..'z', 'A'..'Z', '_'}):
        inc j
        while j < nameTemplate.len and
            nameTemplate[j] in {'a'..'z', 'A'..'Z', '0'..'9', '_'}:
          inc j
        let token = nameTemplate[i+1 ..< j]
        # Longest column name that matches this token (not just prefix-match —
        # the token IS the full identifier, so exact match wins)
        var bestLen = 0
        var bestIdx = -1
        for k, hdr in headers:
          if hdr == token and hdr.len > bestLen:
            bestLen = hdr.len
            bestIdx = k
        if bestIdx >= 0:
          result.add(row[bestIdx].repr)
          i = j
        else:
          warning("where: unknown column '" & token &
                  "' in test name template; leaving literal", row[0])
          result.add('#')
          inc i
      else:
        result.add('#')
        inc i
    else:
      result.add(nameTemplate[i])
      inc i
