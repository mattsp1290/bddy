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
## Scope: only given/also/where vars are block-wide and visible in cleanup:.
##   act/then/unlabeled vars live inside the inner try and are not visible there.
##   Declare vars in given: if they need to be accessed in cleanup:.
##
## Generated block structure (without cleanup):
##   block:
##     [bddyCaughtExc decl]
##     [given/also/where stmts]       ← preBody
##     [act inner-try stmts]          ← coreBody
##     [then power-assert stmts]      ← coreBody
##     [unconsumed-exc reraise]
##     bddyCoreSucceeded = true       ← marks successful core completion
##     conductorTestEnded(tsOk)       ← after coreBody, at block end
##
## Generated block structure (with cleanup):
##   block:
##     [bddyCaughtExc decl]
##     [bddyCoreSucceeded decl = false]  ← in preBody, visible to finally
##     [given/also/where stmts]          ← preBody
##     try:
##       [act inner-try stmts]           ← coreBody
##       [then power-assert stmts]       ← coreBody
##       [unconsumed-exc reraise]
##       bddyCoreSucceeded = true        ← set after all coreBody succeeds
##     finally:
##       try: [cleanup stmts]
##       except Exception as bddyCleanupExc:
##         if bddyCoreSucceeded:         ← test passed → cleanup error propagates
##           raise                       ← test failed → cleanup error is discarded
##     conductorTestEnded(tsOk)          ← AFTER try/finally; never reached on error
##
## Cleanup exception semantics (test failure wins):
##   if test fails AND cleanup raises, cleanup exception is silently discarded
##   so the test failure propagates unmasked. If test passes and cleanup raises,
##   the cleanup error is reported as tsError.
import macros
import bddy/transform

const passLabels    = ["given", "also", "where"]
const cleanupLabels = ["cleanup"]
const actLabels     = ["act"]
const assertLabels  = ["then", "verify", "assert"]

proc containsThrownOrNotThrown(node: NimNode): bool =
  ## Recursively checks whether node contains a thrown(T) or notThrown(T) call.
  ## Delegates to isThrownCall (same recognizer used by the rewriter in transform.nim).
  if isThrownCall(node): return true
  for child in node:
    if containsThrownOrNotThrown(child): return true
  return false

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
  ## given/also/where → preBody (in shared block scope, visible everywhere).
  ## act/then         → coreBody (inside inner try body when cleanup present).
  ## cleanup          → protected finally:
  ##   - bddyCoreSucceeded flag (set after all of coreBody completes) lets the
  ##     finally decide whether to propagate cleanup errors.
  ##   - If test passed (flag=true), cleanup errors propagate → tsError.
  ##   - If test failed (flag=false), cleanup errors are discarded → test failure wins.
  ## conductorTestEnded(tsOk) is emitted AFTER the try/finally so it is never
  ## reached when cleanup or coreBody raises — single dispatch guaranteed.

  var preBody     = newNimNode(nnkStmtList)
  var coreBody    = newNimNode(nnkStmtList)
  var finallyBody = newNimNode(nnkStmtList)

  # Pre-scan: determine whether any act: block exists before processing then: blocks.
  # This ensures the "require an act: block" error is accurate regardless of source order.
  var hasActBlock = false
  for stmt in body:
    if stmt.kind in {nnkCall, nnkCommand} and stmt.len >= 2 and
        stmt[0].kind == nnkIdent and stmt[0].strVal in actLabels:
      hasActBlock = true
      break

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
      for s in blockBody: finallyBody.add(s.copyNimTree())
    elif label in actLabels:
      # Inner try/except: captures exceptions so then: can use thrown/notThrown
      let actStmts = blockBody.copyNimTree()
      let catchBranch = newTree(nnkExceptBranch,
        newTree(nnkInfix, ident("as"), ident("Exception"), ident("bddyActExc")),
        newTree(nnkStmtList,
          newTree(nnkAsgn, ident("bddyCaughtExc"), ident("bddyActExc"))))
      coreBody.add(newTree(nnkTryStmt, actStmts, catchBranch))
    elif label in assertLabels:
      if not hasActBlock and containsThrownOrNotThrown(blockBody):
        error("thrown()/notThrown() require an act: block in the same it: test", stmt)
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

  # Assemble the shared block:
  #   preBody (given vars), then coreBody inside inner try/finally (or bare).
  # conductorTestEnded(tsOk) is placed AFTER the try/finally so it is only
  # reached when both coreBody and cleanup complete without exception.
  var sharedBody = newNimNode(nnkStmtList)
  for s in preBody: sharedBody.add(s)

  if finallyBody.len > 0:
    # Declare bddyCoreSucceeded in preBody so it's visible in the finally clause.
    # It stays false if coreBody raises, true only if coreBody completes fully.
    let succeededId = ident("bddyCoreSucceeded")
    let succeededDecl = newTree(nnkVarSection,
      newTree(nnkIdentDefs,
        newTree(nnkPragmaExpr,
          succeededId,
          newTree(nnkPragma, ident("used"))),
        ident("bool"),
        newLit(false)))
    sharedBody.add(succeededDecl)

    # Set bddyCoreSucceeded = true at the very end of coreBody (only reached if no raises)
    coreBody.add(newTree(nnkAsgn, succeededId, newLit(true)))

    # Protected finally: wrap cleanup in try/except.
    # If bddyCoreSucceeded == true (test passed), re-raise cleanup error → tsError.
    # If bddyCoreSucceeded == false (test failed), swallow cleanup error → test failure wins.
    let reraiseIfSucceeded = newTree(nnkIfStmt,
      newTree(nnkElifBranch,
        succeededId,
        newTree(nnkStmtList, newTree(nnkRaiseStmt, newEmptyNode()))))

    # Catch without binding (bare `raise` re-raises the caught exception)
    let cleanupExceptBranch = newTree(nnkExceptBranch,
      ident("Exception"),
      newTree(nnkStmtList, reraiseIfSucceeded))

    let finallyNode = newNimNode(nnkFinally)
    finallyNode.add(newTree(nnkTryStmt, finallyBody, cleanupExceptBranch))

    sharedBody.add(newTree(nnkTryStmt, coreBody, finallyNode))
  else:
    for s in coreBody: sharedBody.add(s)

  # tsOk is AFTER the try/finally: never reached when cleanup or coreBody raises
  sharedBody.add(newCall(ident("conductorTestEnded"), ident("tsOk")))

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
