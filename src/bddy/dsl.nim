## DSL macros for bddy: spec, it, xit.
##
## spec "Suite name":
##   it "test name":
##     given:  <setup — in shared block scope; vars visible in act: and then:>
##     act:    <code under test — exceptions captured to bddyCaughtExc>
##     then:   <power-assert statements — transform via transformThenBody>
##     cleanup: <teardown — runs in try/finally inside block, sees given: vars>
##     where:  <pipe-table — generates N independent test cases, one per data row>
##
## Block labels: given, act, then, verify/assert, also, where, cleanup.
## then: — power-assert assertions; requires separate act: for thrown()/notThrown().
## verify:/assert: — combined act+then shorthand for pure-function testing;
##   mutually exclusive with act: and then:; thrown()/notThrown() are not allowed
##   (the fused block cannot separate raising from asserting — use act:/then: instead).
## also: — continuation; inherits the transformation mode of the most recently
##   mode-setting block (given:/act:/then:/verify:); where:/cleanup: do not set mode.
##   given: → plain setup; act: → captured action (first exception wins);
##   then: → power-asserted (thrown()/notThrown() valid if act: present);
##   verify: → power-asserted (thrown()/notThrown() rejected — no exception seam).
## act: exceptions are captured into `bddyCaughtExc` for thrown/notThrown.
## `when` is a Nim keyword and cannot be a bare block label; use `act:` instead.
## Scope: only given: vars (and also: following given:) are block-wide; act:/then:/also:
##   (in act/then mode) vars live in coreBody and are not visible in cleanup:.
##   where: column bindings are prepended before given: so they are also visible.
##   act/then/unlabeled vars live inside the inner try and are not visible there.
##   Declare vars in given: if they need to be accessed in cleanup:.
##
## where: table: each data row generates an independent block: with column
## let-bindings in scope before given:. Test names get [0], [1], ... appended,
## and #colName patterns in the name string are interpolated with cell repr.
##
## Generated block structure (without cleanup):
##   block:
##     [colBindings]                  ← where: let bindings (if present)
##     [bddyCaughtExc decl]
##     [given/also stmts]             ← preBody
##     [act inner-try stmts]          ← coreBody
##     [then power-assert stmts]      ← coreBody
##     [unconsumed-exc reraise]
##     conductorTestEnded(tsOk)       ← after coreBody, at block end
##
## Generated block structure (with cleanup):
##   block:
##     [colBindings]
##     [bddyCaughtExc decl]
##     [bddyCoreSucceeded decl = false]  ← visible to finally
##     [given/also stmts]
##     try:
##       [act inner-try stmts]           ← coreBody
##       [then power-assert stmts]       ← coreBody
##       [unconsumed-exc reraise]
##       bddyCoreSucceeded = true        ← set after all of coreBody succeeds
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
import bddy/where
import bddy/lifecycle

const passLabels    = ["given"]
const alsoLabels    = ["also"]
const whereLabels   = ["where"]
const cleanupLabels = ["cleanup"]
const actLabels     = ["act"]
const assertLabels  = ["then"]
const verifyLabels  = ["verify", "assert"]  ## combined act+then for pure-function testing

proc containsThrownOrNotThrown(node: NimNode): bool =
  ## Recursively checks whether node contains a thrown(T) or notThrown(T) call.
  ## Delegates to isThrownCall (same recognizer used by the rewriter in transform.nim).
  if isThrownCall(node): return true
  for child in node:
    if containsThrownOrNotThrown(child): return true
  return false

proc buildOneTestCase(testName: NimNode, preBody, coreBody, finallyBody: NimNode,
    colBindings: NimNode,
    assertBranch, defectBranch, errorBranch: NimNode): NimNode =
  ## Assemble the complete code for a single test case.
  ## colBindings: let stmts prepended before preBody (empty nnkStmtList if no where:).
  ## coreBody must NOT yet include `bddyCoreSucceeded = true` — added here if cleanup present.
  var sharedBody = newNimNode(nnkStmtList)
  for s in colBindings: sharedBody.add(s.copyNimTree())
  for s in preBody:     sharedBody.add(s.copyNimTree())

  let rowCore = coreBody.copyNimTree()

  if finallyBody.len > 0:
    let succeededId = ident("bddyCoreSucceeded")
    let succeededDecl = newTree(nnkVarSection,
      newTree(nnkIdentDefs,
        newTree(nnkPragmaExpr, succeededId, newTree(nnkPragma, ident("used"))),
        ident("bool"), newLit(false)))
    sharedBody.add(succeededDecl)
    rowCore.add(newTree(nnkAsgn, ident("bddyCoreSucceeded"), newLit(true)))

    let reraiseIfSucceeded = newTree(nnkIfStmt,
      newTree(nnkElifBranch,
        succeededId,
        newTree(nnkStmtList, newTree(nnkRaiseStmt, newEmptyNode()))))

    let cleanupExceptBranch = newTree(nnkExceptBranch,
      ident("Exception"),
      newTree(nnkStmtList, reraiseIfSucceeded))

    let finallyNode = newNimNode(nnkFinally)
    finallyNode.add(newTree(nnkTryStmt, finallyBody.copyNimTree(), cleanupExceptBranch))
    sharedBody.add(newTree(nnkTryStmt, rowCore, finallyNode))
  else:
    for s in rowCore: sharedBody.add(s)

  sharedBody.add(newCall(ident("conductorTestEnded"), ident("tsOk")))
  let blockNode = newTree(nnkBlockStmt, newEmptyNode(), sharedBody)

  # BddySkipError must be caught before CatchableError (it is a subtype).
  let skipBranch = newTree(nnkExceptBranch,
    newTree(nnkInfix, ident("as"), ident("BddySkipError"), ident("bddyEx")),
    newTree(nnkStmtList,
      newCall(ident("conductorTestEnded"), ident("tsSkipped"),
        newDotExpr(ident("bddyEx"), ident("msg")))))

  result = newNimNode(nnkStmtList)
  result.add(newCall(ident("conductorTestStarted"), testName))
  result.add(newTree(nnkTryStmt, newTree(nnkStmtList, blockNode),
    assertBranch.copyNimTree(), defectBranch.copyNimTree(), skipBranch,
    errorBranch.copyNimTree()))

macro spec*(name: string, body: untyped): untyped =
  ## Suite block: wraps it/xit calls with suite lifecycle signals.
  ##
  ## Lifecycle hooks (all optional, each takes an indented body):
  ##   beforeAll:  runs once before all it blocks in this suite
  ##   afterAll:   runs once after all it blocks (in finally — runs even on test failure)
  ##   beforeEach: injected as given: into every it/xit in this suite
  ##   afterEach:  injected as cleanup: into every it/xit in this suite
  ##
  ## Nested spec support:
  ##   A spec block nested directly inside another spec is supported.
  ##   The outer name is prepended to the inner name: spec "Outer" / spec "Inner"
  ##   produces suite name "Outer > Inner" in formatter output.
  ##   Hook ordering: beforeAll/beforeEach fire outermost-first; afterAll/afterEach
  ##   fire innermost-first (matches RSpec/Jasmine convention).
  ##   beforeAll at each level runs once per level, not once globally.
  ##
  ## Known limitations:
  ##   Hooks only inject into top-level it/xit calls; hooks do not propagate into
  ##   it calls nested inside for/block/when constructs.
  ##   If an outer spec has both a nested spec AND top-level it calls after the nested
  ##   spec, those later it calls will report the nested suite name (conductorSuite is
  ##   a global that the inner spec overwrites). Avoid mixing at the same level.
  let outerName = name.strVal
  let hooks = extractLifecycleHooks(body)
  let injected = injectHooks(hooks)  # injects into it/xit; nested spec nodes pass through

  # Propagate outer beforeEach/afterEach into nested spec calls, and concatenate names.
  # This must run after injectHooks so that top-level it/xit nodes already have hooks
  # injected, and we only apply the nested-spec path to actual spec calls.
  var processedStmts = newNimNode(nnkStmtList)
  for stmt in injected:
    if stmt.kind in {nnkCall, nnkCommand} and stmt.len >= 3 and
        stmt[0].kind == nnkIdent and stmt[0].strVal == "spec":
      # Nested spec: rename "Inner" → "Outer > Inner" and inject outer per-test hooks.
      let newStmt = stmt.copyNimTree()
      if newStmt[1].kind == nnkStrLit:
        newStmt[1] = newLit(outerName & " > " & newStmt[1].strVal)
      var newBody = newNimNode(nnkStmtList)
      # Prepend outer beforeEach so the inner spec extracts it first (outermost-first).
      if hooks.beforeEach.len > 0:
        newBody.add(newTree(nnkCall, ident("beforeEach"), hooks.beforeEach.copyNimTree()))
      for s in newStmt[^1]: newBody.add(s)
      # Append outer afterEach so the inner spec extracts it last (innermost-first).
      if hooks.afterEach.len > 0:
        newBody.add(newTree(nnkCall, ident("afterEach"), hooks.afterEach.copyNimTree()))
      newStmt[^1] = newBody
      processedStmts.add(newStmt)
    else:
      processedStmts.add(stmt)

  # Build inner body: beforeAll stmts followed by the (optionally finally-wrapped) it blocks.
  var innerBody = newNimNode(nnkStmtList)
  for s in hooks.beforeAll: innerBody.add(s.copyNimTree())

  if hooks.afterAll.len > 0:
    # afterAll stmts run in finally so they execute even when a test fails/errors
    let finallyNode = newNimNode(nnkFinally)
    for s in hooks.afterAll: finallyNode.add(s.copyNimTree())
    innerBody.add(newTree(nnkTryStmt, processedStmts, finallyNode))
  else:
    for stmt in processedStmts: innerBody.add(stmt)

  # Outer finally: conductorSuiteEnded always fires, even if beforeAll raises.
  result = newNimNode(nnkStmtList)
  result.add(newCall(ident("conductorSuiteStarted"), name))
  let outerFinallyNode = newNimNode(nnkFinally)
  outerFinallyNode.add(newCall(ident("conductorSuiteEnded")))
  result.add(newTree(nnkTryStmt, innerBody, outerFinallyNode))

proc itImpl(name: NimNode, body: NimNode): NimNode =
  ## Test case block.
  ## given/also → preBody (in shared block scope, visible everywhere).
  ## where:     → parse pipe-table; generate N test cases (one per data row).
  ## act/then   → coreBody (inside inner try body when cleanup present).
  ## cleanup    → protected finally:
  ##   - bddyCoreSucceeded flag (set after all of coreBody completes) lets the
  ##     finally decide whether to propagate cleanup errors.
  ##   - If test passed (flag=true), cleanup errors propagate → tsError.
  ##   - If test failed (flag=false), cleanup errors are discarded → test failure wins.
  ## conductorTestEnded(tsOk) is emitted AFTER the try/finally so it is never
  ## reached when cleanup or coreBody raises — single dispatch guaranteed.

  var preBody     = newNimNode(nnkStmtList)
  var coreBody    = newNimNode(nnkStmtList)
  var finallyBody = newNimNode(nnkStmtList)
  var hasWhereTable = false
  var whereTable: WhereTable

  # Pre-scan: track explicit act: and verify:/assert: blocks separately.
  # hasActBlock = true means then: may use thrown()/notThrown().
  # hasExplicitActBlock is used for the verify: mutual-exclusion check.
  var hasActBlock = false         ## true if act: OR verify:/assert: present
  var hasExplicitActBlock = false ## true only if explicit act: present
  for stmt in body:
    if stmt.kind in {nnkCall, nnkCommand} and stmt.len >= 2 and
        stmt[0].kind == nnkIdent and stmt[^1].kind == nnkStmtList:
      if stmt[0].strVal in actLabels:
        hasActBlock = true
        hasExplicitActBlock = true
        break
      elif stmt[0].strVal in verifyLabels:
        hasActBlock = true
        # don't break — keep scanning for an act: block (which would be a conflict)

  # Declare bddyCaughtExc seam for thrown/notThrown rewrite.
  # {.used.} suppresses the unused-var hint when no act:/thrown: is present.
  preBody.add(newTree(nnkVarSection,
    newTree(nnkIdentDefs,
      newTree(nnkPragmaExpr,
        ident("bddyCaughtExc"),
        newTree(nnkPragma, ident("used"))),
      newTree(nnkRefTy, ident("Exception")),
      newNilLit())))

  var hasVerifyBlock = false   ## track verify:/assert: to enforce mutual-exclusion
  var hasThenBlock   = false   ## track then: to enforce mutual-exclusion with verify:

  type AlsoMode = enum amNone, amGiven, amAct, amThen, amVerify
  var alsoMode = amNone        ## context for also: continuation dispatch

  for stmt in body:
    # Guard: skip nodes that cannot be block-label calls (e.g. if/for, non-ident heads).
    # Block labels always end with an nnkStmtList (the indented body after the colon);
    # function calls like skip("reason") end with their last argument, which is NOT an
    # nnkStmtList — so they fall through to coreBody rather than the label dispatch.
    if stmt.kind notin {nnkCall, nnkCommand} or stmt.len < 2 or
        stmt[0].kind != nnkIdent or stmt[^1].kind != nnkStmtList:
      coreBody.add(stmt)
      continue
    let label     = stmt[0].strVal
    let blockBody = stmt[^1]
    if label in passLabels:
      for s in blockBody: preBody.add(s)
      alsoMode = amGiven
    elif label in whereLabels:
      if hasWhereTable:
        error("only one where: block per it test is allowed", stmt)
      whereTable = parseWhereTable(blockBody)
      hasWhereTable = true
    elif label in cleanupLabels:
      for s in blockBody: finallyBody.add(s.copyNimTree())
      # cleanup: does not set alsoMode — a following also: inherits from the prior mode
    elif label in actLabels:
      if hasVerifyBlock:
        error("act: cannot coexist with verify:/assert: in the same it test; " &
              "use either act:/then: or verify:/assert:, not both", stmt)
      # Inner try/except: captures exceptions so then: can use thrown/notThrown.
      # BddySkipError is re-raised before the generic Exception capture so that
      # skip() inside act: propagates to the outer skipBranch (tsSkipped) rather
      # than being stored in bddyCaughtExc and potentially producing a false tsOk.
      let actStmts = blockBody.copyNimTree()
      let skipPassthrough = newTree(nnkExceptBranch,
        ident("BddySkipError"),
        newTree(nnkStmtList, newTree(nnkRaiseStmt, newEmptyNode())))
      let catchBranch = newTree(nnkExceptBranch,
        newTree(nnkInfix, ident("as"), ident("Exception"), ident("bddyActExc")),
        newTree(nnkStmtList,
          newTree(nnkAsgn, ident("bddyCaughtExc"), ident("bddyActExc"))))
      coreBody.add(newTree(nnkTryStmt, actStmts, skipPassthrough, catchBranch))
      alsoMode = amAct
    elif label in verifyLabels:
      # verify:/assert: — combined act+then shorthand for pure-function testing.
      # Cannot coexist with a separate act: or then: block.
      # thrown()/notThrown() rejected at compile time: the fused block cannot
      # separate raising from asserting, so they would always be degenerate.
      if hasVerifyBlock:
        error("only one verify:/assert: block per it test is allowed", stmt)
      if hasExplicitActBlock:
        error("verify:/assert: cannot coexist with act: in the same it test; " &
              "use either act:/then: or verify:/assert:, not both", stmt)
      if hasThenBlock:
        error("verify:/assert: cannot coexist with then: in the same it test; " &
              "use either act:/then: or verify:/assert:, not both", stmt)
      if containsThrownOrNotThrown(blockBody):
        error("thrown()/notThrown() cannot be used inside verify:/assert:; " &
              "use a separate act:/then: pair for exception testing", stmt)
      hasVerifyBlock = true
      # BddySkipError passthrough only; no generic catch — non-skip exceptions
      # propagate to the outer handler (AssertionDefect → tsFailed, others → tsError).
      let verifyStmts = transformThenBody(blockBody)
      let skipPassthrough = newTree(nnkExceptBranch,
        ident("BddySkipError"),
        newTree(nnkStmtList, newTree(nnkRaiseStmt, newEmptyNode())))
      coreBody.add(newTree(nnkTryStmt, verifyStmts, skipPassthrough))
      alsoMode = amVerify  ## verify: has no exception seam — also: must reject thrown()
    elif label in assertLabels:
      if hasVerifyBlock:
        error("then: cannot coexist with verify:/assert: in the same it test; " &
              "use either act:/then: or verify:/assert:, not both", stmt)
      hasThenBlock = true
      if not hasActBlock and containsThrownOrNotThrown(blockBody):
        error("thrown()/notThrown() require an act: block in the same it: test", stmt)
      coreBody.add(transformThenBody(blockBody))
      alsoMode = amThen
    elif label in alsoLabels:
      # Continuation: inherits the transformation mode of the most recently
      # mode-setting block (given/act/then/verify); where:/cleanup: do not affect mode.
      # Does not update alsoMode.
      case alsoMode
      of amNone, amGiven:
        for s in blockBody: preBody.add(s)
      of amAct:
        # also: extends the act phase. Capture-if-nil: the first raised exception
        # wins so that a subsequent also: raise cannot overwrite the act: exception.
        let alsoStmts = blockBody.copyNimTree()
        let skipPassthrough = newTree(nnkExceptBranch,
          ident("BddySkipError"),
          newTree(nnkStmtList, newTree(nnkRaiseStmt, newEmptyNode())))
        let captureIfNil = newTree(nnkIfStmt,
          newTree(nnkElifBranch,
            newTree(nnkInfix, ident("=="), ident("bddyCaughtExc"), newNilLit()),
            newTree(nnkStmtList,
              newTree(nnkAsgn, ident("bddyCaughtExc"), ident("bddyActExc")))))
        let catchBranch = newTree(nnkExceptBranch,
          newTree(nnkInfix, ident("as"), ident("Exception"), ident("bddyActExc")),
          newTree(nnkStmtList, captureIfNil))
        coreBody.add(newTree(nnkTryStmt, alsoStmts, skipPassthrough, catchBranch))
      of amThen:
        # also: extends assertion phase after then: — act: seam present, thrown() valid.
        if not hasActBlock and containsThrownOrNotThrown(blockBody):
          error("thrown()/notThrown() require an act: block in the same it: test", stmt)
        coreBody.add(transformThenBody(blockBody))
      of amVerify:
        # also: extends assertion phase after verify: — no exception seam, thrown() banned.
        if containsThrownOrNotThrown(blockBody):
          error("thrown()/notThrown() cannot be used in also: after verify:/assert:; " &
                "use a separate act:/then: pair for exception testing", stmt)
        coreBody.add(transformThenBody(blockBody))
    else:
      error("unknown block label '" & label &
            "', expected: given/act/then/verify/assert/also/where/cleanup", stmt)

  # Re-raise any unconsumed act: exception so it becomes tsError, not spurious tsOk.
  let bddyCaughtExcId = ident("bddyCaughtExc")
  coreBody.add(quote do:
    if `bddyCaughtExcId` != nil:
      raise `bddyCaughtExcId`)

  # Build exception branches (shared across all generated test cases)
  let assertBranch = newTree(nnkExceptBranch,
    newTree(nnkInfix, ident("as"), ident("AssertionDefect"), ident("bddyEx")),
    newTree(nnkStmtList,
      newCall(ident("conductorTestEnded"), ident("tsFailed"),
        newDotExpr(ident("bddyEx"), ident("msg")))))

  let defectBranch = newTree(nnkExceptBranch,
    newTree(nnkInfix, ident("as"), ident("Defect"), ident("bddyEx")),
    newTree(nnkStmtList,
      newCall(ident("conductorTestEnded"), ident("tsError"),
        newDotExpr(ident("bddyEx"), ident("msg")))))

  let errorBranch = newTree(nnkExceptBranch,
    newTree(nnkInfix, ident("as"), ident("CatchableError"), ident("bddyEx")),
    newTree(nnkStmtList,
      newCall(ident("conductorTestEnded"), ident("tsError"),
        newDotExpr(ident("bddyEx"), ident("msg")))))

  result = newNimNode(nnkStmtList)
  let emptyBindings = newNimNode(nnkStmtList)

  if not hasWhereTable:
    for s in buildOneTestCase(name, preBody, coreBody, finallyBody, emptyBindings,
        assertBranch, defectBranch, errorBranch):
      result.add(s)
  else:
    if name.kind != nnkStrLit:
      error("where: test name must be a string literal for row name interpolation", name)
    let nameStr = name.strVal
    validateNameTemplate(nameStr, whereTable.headers, name)
    for i, row in whereTable.rows:
      let rowName = interpolateName(nameStr, whereTable.headers, row) & " [" & $i & "]"
      var colBindings = newNimNode(nnkStmtList)
      for j, hdr in whereTable.headers:
        colBindings.add(newTree(nnkLetSection,
          newTree(nnkIdentDefs,
            newTree(nnkPragmaExpr, ident(hdr), newTree(nnkPragma, ident("used"))),
            newEmptyNode(),
            row[j].copyNimTree())))
      for s in buildOneTestCase(newLit(rowName), preBody, coreBody, finallyBody,
          colBindings, assertBranch, defectBranch, errorBranch):
        result.add(s)

macro it*(name: string, body: untyped): untyped =
  ## Test case block. See module doc for block-label semantics.
  result = itImpl(name, body)

macro xit*(name: string, body: untyped): untyped =
  ## Pending test: prepends skip() as first statement so the test is reported as tsSkipped.
  ## The body is still parsed (labels apply normally); skip() fires before any body code.
  ##
  ## Note: unlike the previous xit implementation, the body IS fully macro-expanded
  ## and type-checked at compile time (it just never runs at runtime). This means
  ## `xit "todo": notYetDeclaredSymbol()` will fail to compile. Use a `discard` body
  ## or remove the body contents when parking a truly not-yet-written test.
  var newBody = newNimNode(nnkStmtList)
  newBody.add(newCall(ident("skip")))
  for s in body:
    newBody.add(s)
  result = itImpl(name, newBody)
