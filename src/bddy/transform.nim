## Power-assert NimNode transformer for bddy.
##
## transformThenBody rewrites a then:/verify: statement list so that
## comparison assertions emit captured LHS/RHS values on failure.
## Seam contract: uses the fixed ident "bddyCaughtExc" (not genSym) to
## reference the exception captured by the enclosing act:/try-except.
## exceptions.nim (bddy-5iz) must bind the same name.
##
## Scope: top-level statements only. Assertions nested inside if/for/block
## bodies are not power-asserted.
## Void-return escape hatch: wrap side-effecting calls with `discard` so they
## are not wrapped by wrapBoolAssertion (e.g. `discard sideEffect()`).
## Failure message format: std/unittest check format:
##   file(line, col): Check failed: <expr>
##   <sub-expr> was <value>  -- one line per non-literal captured operand
## Literal operands are skipped; "1 was 1" is noise. "Literal" is broader than
## nnkLiterals: includes true/false (nnkIdent), array/set constructors (nnkBracket/
## nnkCurly). The embedded lineInfo path is absolute (build-machine specific).
## AssertionDefect is a Defect; callers must not compile with --panics:on.
import macros

const comparisonOps = ["==", "!=", "<", "<=", ">", ">=",
                        "in", "notin", "is", "isnot"]

proc isLiteralOperand(n: NimNode): bool =
  ## Returns true when n is a literal that does not need a "was" line.
  ## Covers nnkLiterals (numeric/string/nil tokens), boolean idents, and
  ## collection constructors (nnkBracket/nnkCurly) whose printed value equals
  ## the source text — all noise-free skips.
  if n.kind in nnkLiterals: return true
  if n.kind == nnkIdent and n.strVal in ["true", "false"]: return true
  if n.kind in {nnkBracket, nnkCurly}: return true
  false

proc isThrownCall*(node: NimNode): bool =
  ## Returns true when node is a thrown(T) or notThrown(T) call with one type arg.
  ## Exported so dsl.nim can reuse this recognizer (single source of truth).
  node.kind in {nnkCall, nnkCommand} and
  node.len >= 2 and
  node[0].kind == nnkIdent and
  node[0].strVal in ["thrown", "notThrown"]

proc rewriteThrownExpr(node: NimNode): NimNode =
  ## thrown(T)    → if bddyCaughtExc of T: bddyCaughtExc else: nil
  ## notThrown(T) → bddyCaughtExc == nil or not (bddyCaughtExc of T)
  let caughtExc = ident("bddyCaughtExc")
  let excType = node[1].copyNimTree()
  if node[0].strVal == "thrown":
    result = newTree(nnkIfExpr,
      newTree(nnkElifExpr,
        newTree(nnkInfix, ident("of"), caughtExc, excType),
        caughtExc.copyNimTree()),
      newTree(nnkElseExpr, newNilLit()))
  else:
    result = newTree(nnkPar,
      newTree(nnkInfix, ident("or"),
        newTree(nnkInfix, ident("=="), caughtExc.copyNimTree(), newNilLit()),
        newTree(nnkPrefix, ident("not"),
          newTree(nnkPar,
            newTree(nnkInfix, ident("of"),
              caughtExc.copyNimTree(), excType.copyNimTree())))))

proc wrapBoolAssertion(expr: NimNode): NimNode =
  let msg = newLit(expr.lineInfo & ": Check failed: " & repr(expr))
  result = quote do:
    if not (`expr`):
      raise newException(AssertionDefect, `msg`)

proc wrapInfixAssertion(node: NimNode): NimNode =
  ## Wraps a comparison infix in a block that captures non-literal operands and
  ## emits std/unittest-style failure output on failure:
  ##   file(line, col): Check failed: <expr>
  ##   <sub-expr> was <value>   (one line per non-literal operand only)
  ## Literal operands (nnkLiterals) are skipped — "1 was 1" is noise.
  let op = node[0]
  let lhs = node[1]
  let rhs = node[2]
  let headerLit = newLit(node.lineInfo & ": Check failed: " & repr(node))
  let lhsIsLit = isLiteralOperand(lhs)
  let rhsIsLit = isLiteralOperand(rhs)
  let lhsReprLit = newLit(repr(lhs))
  let rhsReprLit = newLit(repr(rhs))

  if lhsIsLit and rhsIsLit:
    let cond = newTree(nnkInfix, op.copyNimTree(), lhs.copyNimTree(), rhs.copyNimTree())
    result = quote do:
      if not (`cond`):
        raise newException(AssertionDefect, `headerLit`)
  elif not lhsIsLit and rhsIsLit:
    let lhsId = genSym(nskLet, "bddyLhs")
    let lhsStrId = genSym(nskVar, "bddyLhsStr")
    let cond = newTree(nnkInfix, op.copyNimTree(), lhsId.copyNimTree(), rhs.copyNimTree())
    result = quote do:
      block:
        let `lhsId` = `lhs`
        var `lhsStrId` = "<unconvertible>"
        when compiles($`lhsId`): `lhsStrId` = $`lhsId`
        if not (`cond`):
          raise newException(AssertionDefect,
            `headerLit` & "\n" & `lhsReprLit` & " was " & `lhsStrId`)
  elif lhsIsLit and not rhsIsLit:
    let rhsId = genSym(nskLet, "bddyRhs")
    let rhsStrId = genSym(nskVar, "bddyRhsStr")
    let cond = newTree(nnkInfix, op.copyNimTree(), lhs.copyNimTree(), rhsId.copyNimTree())
    result = quote do:
      block:
        let `rhsId` = `rhs`
        var `rhsStrId` = "<unconvertible>"
        when compiles($`rhsId`): `rhsStrId` = $`rhsId`
        if not (`cond`):
          raise newException(AssertionDefect,
            `headerLit` & "\n" & `rhsReprLit` & " was " & `rhsStrId`)
  else:
    let lhsId = genSym(nskLet, "bddyLhs")
    let rhsId = genSym(nskLet, "bddyRhs")
    let lhsStrId = genSym(nskVar, "bddyLhsStr")
    let rhsStrId = genSym(nskVar, "bddyRhsStr")
    let cond = newTree(nnkInfix, op.copyNimTree(), lhsId.copyNimTree(), rhsId.copyNimTree())
    result = quote do:
      block:
        let `lhsId` = `lhs`
        let `rhsId` = `rhs`
        var `lhsStrId` = "<unconvertible>"
        when compiles($`lhsId`): `lhsStrId` = $`lhsId`
        var `rhsStrId` = "<unconvertible>"
        when compiles($`rhsId`): `rhsStrId` = $`rhsId`
        if not (`cond`):
          raise newException(AssertionDefect,
            `headerLit` & "\n" & `lhsReprLit` & " was " & `lhsStrId` &
            "\n" & `rhsReprLit` & " was " & `rhsStrId`)

proc transformLetSection(node: NimNode): NimNode =
  ## Pass nnkLetSection through, but rewrite thrown/notThrown on the RHS of
  ## each binding so the seam ident is substituted before the let is emitted.
  ## Binding semantics: thrown(T) yields ref Exception (or nil); notThrown(T)
  ## yields bool — binding notThrown to a let is unusual but not rejected here.
  ## For thrown(T) bindings, emits `if varName != nil: bddyCaughtExc = nil`
  ## after the let to mark the seam consumed. Returns nnkStmtList when clearing
  ## is needed; nnkLetSection otherwise (transformThenBody flattens both).
  let letSection = node.copyNimTree()
  var clearStmts: seq[NimNode]
  for identDef in letSection:
    if identDef.kind == nnkIdentDefs:
      let rhs = identDef[2]
      if isThrownCall(rhs):
        identDef[2] = rewriteThrownExpr(rhs)
        if rhs[0].strVal == "thrown":
          let varName = identDef[0].copyNimTree()
          let caughtExc = ident("bddyCaughtExc")
          clearStmts.add(quote do:
            if `varName` != nil:
              `caughtExc` = nil)
  if clearStmts.len > 0:
    result = newNimNode(nnkStmtList)
    result.add(letSection)
    for s in clearStmts:
      result.add(s)
  else:
    result = letSection

proc transformStmt(stmt: NimNode): NimNode =
  case stmt.kind
  of nnkInfix:
    let opName = stmt[0].strVal
    if opName in comparisonOps:
      if opName in ["is", "isnot"]:
        # RHS is a type expression, not a value — skip LHS/RHS capture
        return wrapBoolAssertion(stmt)
      return wrapInfixAssertion(stmt)
    # Non-comparison infix (and/or/xor etc.) — wrap as unit; short-circuit is preserved
    # because wrapBoolAssertion does not pre-evaluate operands.
    return wrapBoolAssertion(stmt)
  of nnkIdent, nnkPar:
    # Bare bool ident (e.g. `isReady`) or parenthesised expression.
    return wrapBoolAssertion(stmt)
  of nnkCall, nnkCommand:
    # Check thrown/notThrown BEFORE generic bool-call wrap (ordering-dependent)
    if isThrownCall(stmt):
      let caughtExc = ident("bddyCaughtExc")
      let excType = stmt[1].copyNimTree()
      let thrownMsg = newLit(stmt.lineInfo & ": Check failed: " & repr(stmt))
      if stmt[0].strVal == "thrown":
        return quote do:
          if not (`caughtExc` != nil and `caughtExc` of `excType`):
            raise newException(AssertionDefect, `thrownMsg`)
          `caughtExc` = nil
      else:
        return quote do:
          if not (`caughtExc` == nil or not (`caughtExc` of `excType`)):
            raise newException(AssertionDefect, `thrownMsg`)
    return wrapBoolAssertion(stmt)
  of nnkDotExpr:
    return wrapBoolAssertion(stmt)
  of nnkPrefix:
    return wrapBoolAssertion(stmt)
  of nnkLetSection:
    return transformLetSection(stmt)
  of nnkVarSection, nnkConstSection, nnkAsgn, nnkDiscardStmt,
     nnkIfStmt, nnkCaseStmt, nnkForStmt, nnkWhileStmt,
     nnkBlockStmt, nnkCommentStmt, nnkReturnStmt, nnkBreakStmt,
     nnkContinueStmt, nnkRaiseStmt:
    return stmt
  else:
    return stmt

proc transformThenBody*(body: NimNode): NimNode =
  ## Rewrites each top-level statement in a then:/verify: stmtList for
  ## power assertions. Comparison infix expressions capture LHS/RHS values;
  ## thrown/notThrown calls are rewritten to reference the bddyCaughtExc seam.
  ## transformLetSection may return nnkStmtList (let + seam-clear); flatten it.
  result = newNimNode(nnkStmtList)
  for stmt in body:
    let transformed = transformStmt(stmt)
    if transformed.kind == nnkStmtList:
      for child in transformed:
        result.add(child)
    else:
      result.add(transformed)
