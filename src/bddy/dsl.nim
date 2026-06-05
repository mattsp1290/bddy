## DSL macros for bddy: spec, it, xit.
##
## spec "Suite name":
##   it "test name":
##     given:  <setup — in shared block scope; vars visible in act: and then:>
##     act:    <code under test — exceptions captured to bddyCaughtExc>
##     then:   <power-assert statements — transform via transformThenBody>
##     cleanup: <teardown — runs in try/finally inside block, sees given: vars>
##
## Block labels: given, act, then/verify/assert, also, where, cleanup.
## then:/verify:/assert: are power-assert transformed.
## act: exceptions are captured into `bddyCaughtExc` for thrown/notThrown.
## `when` is a Nim keyword and cannot be a bare block label; use `act:` instead.
##
## Generated block structure (with cleanup):
##   block:
##     bddyCaughtExc decl
##     [given/also/where stmts]       ← preBody  (visible in coreBody + finally)
##     try:
##       [act inner-try stmts]        ← coreBody
##       [then power-assert stmts]    ← coreBody
##       [unconsumed-exc reraise]
##       conductorTestEnded(tsOk)
##     finally:
##       [cleanup stmts]              ← finallyBody
##
## Without cleanup, the try/finally is omitted; coreBody emits directly in block.
import macros
import bddy/transform

const passLabels    = ["given", "also", "where"]
const cleanupLabels = ["cleanup"]
const actLabels     = ["act"]
const assertLabels  = ["then", "verify", "assert"]

macro spec*(name: string, body: untyped): untyped =
  ## Suite block: wraps it/xit calls with suite lifecycle signals.
  result = newNimNode(nnkStmtList)
  result.add(newCall(ident("conductorSuiteStarted"), name))
  for stmt in body:
    result.add(stmt)
  result.add(newCall(ident("conductorSuiteEnded")))

macro xit*(name: string, body: untyped): untyped =
  ## Pending test: skipped without executing body.
  discard body
  result = newNimNode(nnkStmtList)
  result.add(newCall(ident("conductorTestStarted"), name))
  result.add(newCall(ident("conductorTestEnded"), ident("tsSkipped"), newLit("pending")))

macro it*(name: string, body: untyped): untyped =
  ## Test case block.
  ## given/also/where → preBody (before inner try, in shared block scope).
  ## act/then         → coreBody (inside inner try body).
  ## cleanup          → finallyBody (inside finally clause of inner try).
  ## All three share one block: scope so given: vars are visible everywhere.

  var preBody     = newNimNode(nnkStmtList)
  var coreBody    = newNimNode(nnkStmtList)
  var finallyBody = newNimNode(nnkStmtList)

  # Declare bddyCaughtExc seam for thrown/notThrown rewrite.
  # {.used.} suppresses the unused-var hint when no act:/thrown: is present.
  preBody.add(newTree(nnkVarSection,
    newTree(nnkIdentDefs,
      newTree(nnkPragmaExpr,
        ident("bddyCaughtExc"),
        newTree(nnkPragma, ident("used"))),
      newTree(nnkRefTy, ident("Exception")),
      newNilLit())))

  for stmt in body:
    # Guard: skip nodes that cannot be block-label calls (e.g. if/for, non-ident heads)
    if stmt.kind notin {nnkCall, nnkCommand} or stmt.len < 2 or
        stmt[0].kind != nnkIdent:
      coreBody.add(stmt)
      continue
    let label     = stmt[0].strVal
    let blockBody = stmt[^1]
    if label in passLabels:
      for s in blockBody: preBody.add(s)
    elif label in cleanupLabels:
      for s in blockBody: finallyBody.add(s)
    elif label in actLabels:
      # Inner try/except: captures exceptions so then: can use thrown/notThrown
      let actStmts = blockBody.copyNimTree()
      let catchBranch = newTree(nnkExceptBranch,
        newTree(nnkInfix, ident("as"), ident("Exception"), ident("bddyActExc")),
        newTree(nnkStmtList,
          newTree(nnkAsgn, ident("bddyCaughtExc"), ident("bddyActExc"))))
      coreBody.add(newTree(nnkTryStmt, actStmts, catchBranch))
    elif label in assertLabels:
      coreBody.add(transformThenBody(blockBody))
    else:
      error("unknown block label '" & label &
            "', expected: given/act/then/verify/assert/also/where/cleanup", stmt)

  # Re-raise any unconsumed act: exception so it becomes tsError, not spurious tsOk.
  # thrown(T) clears bddyCaughtExc on success; if still set here the exception escaped.
  let bddyCaughtExcId = ident("bddyCaughtExc")
  coreBody.add(quote do:
    if `bddyCaughtExcId` != nil:
      raise `bddyCaughtExcId`)

  # Success path — last statement in the core body
  coreBody.add(newCall(ident("conductorTestEnded"), ident("tsOk")))

  # Assemble the shared block:
  #   preBody (given vars), then either bare coreBody or try{core}finally{cleanup}
  var sharedBody = newNimNode(nnkStmtList)
  for s in preBody: sharedBody.add(s)

  if finallyBody.len > 0:
    let finallyNode = newNimNode(nnkFinally)
    for s in finallyBody: finallyNode.add(s)
    sharedBody.add(newTree(nnkTryStmt, coreBody, finallyNode))
  else:
    for s in coreBody: sharedBody.add(s)

  let blockNode = newTree(nnkBlockStmt, newEmptyNode(), sharedBody)

  # except AssertionDefect as bddyEx → tsFailed
  let assertBranch = newTree(nnkExceptBranch,
    newTree(nnkInfix, ident("as"), ident("AssertionDefect"), ident("bddyEx")),
    newTree(nnkStmtList,
      newCall(ident("conductorTestEnded"), ident("tsFailed"),
        newDotExpr(ident("bddyEx"), ident("msg")))))

  # except Defect as bddyEx → tsError (non-assertion defects like IndexDefect)
  let defectBranch = newTree(nnkExceptBranch,
    newTree(nnkInfix, ident("as"), ident("Defect"), ident("bddyEx")),
    newTree(nnkStmtList,
      newCall(ident("conductorTestEnded"), ident("tsError"),
        newDotExpr(ident("bddyEx"), ident("msg")))))

  # except CatchableError as bddyEx → tsError
  let errorBranch = newTree(nnkExceptBranch,
    newTree(nnkInfix, ident("as"), ident("CatchableError"), ident("bddyEx")),
    newTree(nnkStmtList,
      newCall(ident("conductorTestEnded"), ident("tsError"),
        newDotExpr(ident("bddyEx"), ident("msg")))))

  result = newNimNode(nnkStmtList)
  result.add(newCall(ident("conductorTestStarted"), name))
  result.add(newTree(nnkTryStmt,
    newTree(nnkStmtList, blockNode),
    assertBranch, defectBranch, errorBranch))
