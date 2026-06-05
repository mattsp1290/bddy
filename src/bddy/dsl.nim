## DSL macros for bddy: spec, it, xit.
##
## spec "Suite name":
##   it "test name":
##     given:  <setup — pass-through>
##     act:    <code under test — exceptions captured to bddyCaughtExc>
##     then:   <power-assert statements — transform via transformThenBody>
##     cleanup: <teardown — pass-through>
##
## Block labels: given, act, then/verify/assert, also, where, cleanup.
## then:/verify:/assert: are power-assert transformed.
## act: exceptions are captured into `bddyCaughtExc` for thrown/notThrown.
## `when` is a Nim keyword and cannot be a bare block label; use `act:` instead.
## Unknown block labels emit a compile-time error with lineInfo.
import macros
import bddy/transform

const passLabels    = ["given", "also", "where", "cleanup"]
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
  ## Test case block. Processes block-label calls from body:
  ##   - given/also/where/cleanup: emit as-is
  ##   - act: wrap in try/except to capture exceptions to bddyCaughtExc
  ##   - then/verify/assert: power-assert transform via transformThenBody
  ##   - unknown label: compile-time error

  var tryBody = newNimNode(nnkStmtList)

  # Declare bddyCaughtExc seam for thrown/notThrown rewrite.
  # {.used.} suppresses the unused-var hint when no act:/thrown: is present.
  tryBody.add(newTree(nnkVarSection,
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
      tryBody.add(stmt)
      continue
    let label = stmt[0].strVal
    let blockBody = stmt[^1]
    if label in passLabels:
      for s in blockBody: tryBody.add(s)
    elif label in actLabels:
      # Inner try/except: captures exceptions so then: can use thrown/notThrown
      let actStmts = blockBody.copyNimTree()
      let catchBranch = newTree(nnkExceptBranch,
        newTree(nnkInfix, ident("as"), ident("Exception"), ident("bddyActExc")),
        newTree(nnkStmtList,
          newTree(nnkAsgn, ident("bddyCaughtExc"), ident("bddyActExc"))))
      tryBody.add(newTree(nnkTryStmt, actStmts, catchBranch))
    elif label in assertLabels:
      tryBody.add(transformThenBody(blockBody))
    else:
      error("unknown block label '" & label &
            "', expected: given/act/then/verify/assert/also/where/cleanup", stmt)

  # Re-raise any unconsumed act: exception so it becomes tsError, not spurious tsOk.
  # thrown(T) clears bddyCaughtExc on success; if still set here the exception escaped.
  let bddyCaughtExcId = ident("bddyCaughtExc")
  tryBody.add(quote do:
    if `bddyCaughtExcId` != nil:
      raise `bddyCaughtExcId`)

  # Success path at end of try body
  tryBody.add(newCall(ident("conductorTestEnded"), ident("tsOk")))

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
  result.add(newTree(nnkTryStmt, tryBody, assertBranch, defectBranch, errorBranch))
