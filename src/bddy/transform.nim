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
## Failure message format: uses doAssert-style messages for now; structured
## output (AssertionCapture, lineInfo) belongs to bddy-dj2.
import macros

const comparisonOps = ["==", "!=", "<", "<=", ">", ">=",
                        "in", "notin", "is", "isnot"]

proc isThrownCall(node: NimNode): bool =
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
  let exprRepr = newLit(repr(expr))
  result = quote do:
    doAssert `expr`, "assertion failed: " & `exprRepr`

proc wrapInfixAssertion(node: NimNode): NimNode =
  ## Wraps comparison infix in a block that captures LHS and RHS values via
  ## genSym'd lets and emits them in the failure message.
  ## Uses genSym to avoid shadowing user vars in the enclosing scope.
  ## The original operator node is used verbatim to preserve in/notin semantics.
  let op = node[0]
  let lhs = node[1]
  let rhs = node[2]
  let opStr = newLit($op)
  let lhsRepr = newLit(repr(lhs))
  let rhsRepr = newLit(repr(rhs))
  let lhsId = genSym(nskLet, "bddyLhs")
  let rhsId = genSym(nskLet, "bddyRhs")
  let lhsStrId = genSym(nskVar, "bddyLhsStr")
  let rhsStrId = genSym(nskVar, "bddyRhsStr")
  let cond = newTree(nnkInfix,
    op.copyNimTree(), lhsId.copyNimTree(), rhsId.copyNimTree())
  result = quote do:
    block:
      let `lhsId` = `lhs`
      let `rhsId` = `rhs`
      var `lhsStrId` = "<unconvertible>"
      when compiles($`lhsId`): `lhsStrId` = $`lhsId`
      var `rhsStrId` = "<unconvertible>"
      when compiles($`rhsId`): `rhsStrId` = $`rhsId`
      if not (`cond`):
        doAssert false, "assertion failed: " & `lhsRepr` & " " & `opStr` &
          " " & `rhsRepr` & "\n  LHS: " & `lhsStrId` & "\n  RHS: " & `rhsStrId`

proc transformLetSection(node: NimNode): NimNode =
  ## Pass nnkLetSection through, but rewrite thrown/notThrown on the RHS of
  ## each binding so the seam ident is substituted before the let is emitted.
  ## Binding semantics: thrown(T) yields ref Exception (or nil); notThrown(T)
  ## yields bool — binding notThrown to a let is unusual but not rejected here.
  result = node.copyNimTree()
  for identDef in result:
    if identDef.kind == nnkIdentDefs:
      let rhs = identDef[2]
      if isThrownCall(rhs):
        identDef[2] = rewriteThrownExpr(rhs)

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
      let excTypeRepr = newLit(repr(excType))
      if stmt[0].strVal == "thrown":
        return quote do:
          doAssert `caughtExc` != nil and `caughtExc` of `excType`,
            "assertion failed: expected exception of type " & `excTypeRepr`
      else:
        return quote do:
          doAssert `caughtExc` == nil or not (`caughtExc` of `excType`),
            "assertion failed: expected no exception of type " & `excTypeRepr`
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
  result = newNimNode(nnkStmtList)
  for stmt in body:
    result.add(transformStmt(stmt))
