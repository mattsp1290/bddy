## Lifecycle hook support for the bddy spec macro (bddy-07i).
##
## Provides helpers to extract beforeAll/afterAll/beforeEach/afterEach hooks
## from a spec body and inject beforeEach/afterEach into each it/xit call.
##
## Generated structure in spec:
##   conductorSuiteStarted(name)
##   try:
##     [beforeAll stmts]         ← runs once before all tests
##     try:                      ← only when afterAll stmts present
##       [it blocks with beforeEach in given: and afterEach in cleanup:]
##     finally:
##       [afterAll stmts]        ← runs after all tests; skipped if beforeAll raises
##   finally:
##     conductorSuiteEnded()     ← always fires, even if beforeAll raises
##
## Exception contract:
##   conductorSuiteEnded always fires (outer finally).
##   afterAll fires after all it blocks even when tests fail/error (inner finally),
##   but NOT when beforeAll raises (setup incomplete → teardown skipped).
##   beforeEach/afterEach use the same given:/cleanup: semantics as inside it:.
##
## Known limitation:
##   Hooks only inject into top-level it/xit calls in the spec body; they do NOT
##   propagate into it calls nested inside for loops, block statements, or when
##   expressions. Define hooks at the top level of spec to guarantee injection.
import macros

type LifecycleHooks* = object
  beforeAll*: NimNode  ## stmts run once before all it blocks
  afterAll*: NimNode   ## stmts run once after all it blocks (in finally)
  beforeEach*: NimNode ## stmts injected as given: into each it/xit call
  afterEach*: NimNode  ## stmts injected as cleanup: into each it/xit call
  suiteStmts*: NimNode ## remaining non-hook stmts passed through unchanged

proc extractLifecycleHooks*(body: NimNode): LifecycleHooks =
  ## Scan spec body, separate lifecycle hooks from suite stmts.
  result.beforeAll  = newNimNode(nnkStmtList)
  result.afterAll   = newNimNode(nnkStmtList)
  result.beforeEach = newNimNode(nnkStmtList)
  result.afterEach  = newNimNode(nnkStmtList)
  result.suiteStmts = newNimNode(nnkStmtList)
  for stmt in body:
    if stmt.kind in {nnkCall, nnkCommand} and stmt.len >= 2 and
        stmt[0].kind == nnkIdent and stmt[^1].kind == nnkStmtList:
      case stmt[0].strVal
      of "beforeAll":
        for s in stmt[^1]: result.beforeAll.add(s)
      of "afterAll":
        for s in stmt[^1]: result.afterAll.add(s)
      of "beforeEach":
        for s in stmt[^1]: result.beforeEach.add(s)
      of "afterEach":
        for s in stmt[^1]: result.afterEach.add(s)
      else:
        result.suiteStmts.add(stmt)
    else:
      result.suiteStmts.add(stmt)

proc injectHooks*(hooks: LifecycleHooks): NimNode =
  ## Return suiteStmts with beforeEach/afterEach injected into each it/xit call.
  ## beforeEach is prepended as a given: block; afterEach is appended as cleanup:.
  ## Non-it/xit stmts pass through unmodified.
  result = newNimNode(nnkStmtList)
  for stmt in hooks.suiteStmts:
    if stmt.kind in {nnkCall, nnkCommand} and stmt.len >= 2 and
        stmt[0].kind == nnkIdent and stmt[0].strVal in ["it", "xit"] and
        stmt[^1].kind == nnkStmtList:
      let newIt = stmt.copyNimTree()
      var newBody = newNimNode(nnkStmtList)
      if hooks.beforeEach.len > 0:
        newBody.add(newTree(nnkCall, ident("given"), hooks.beforeEach.copyNimTree()))
      for s in newIt[^1]:
        newBody.add(s)
      if hooks.afterEach.len > 0:
        newBody.add(newTree(nnkCall, ident("cleanup"), hooks.afterEach.copyNimTree()))
      newIt[^1] = newBody
      result.add(newIt)
    else:
      result.add(stmt)
