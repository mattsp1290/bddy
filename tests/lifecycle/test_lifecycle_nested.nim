## Nested spec hook ordering tests (bddy-d7j).
## Verifies that when a spec is nested inside another spec:
##   - beforeAll/beforeEach fire outermost-first
##   - afterAll/afterEach fire innermost-first (RSpec/Jasmine convention)
##   - Suite name is concatenated as "Outer > Inner" (or "A > B > C" for 3 levels)
##
## Done criterion: a two-level nested spec has hooks fire in the correct
## outermost-first/innermost-last order, verified by recording hook call order.

import bddy

type NestedCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: NestedCollector, r: TestResult) {.gcsafe.} = f.results.add(r)
method suiteStarted*(f: NestedCollector, suiteName: string) {.gcsafe.} = discard
method suiteEnded*(f: NestedCollector) {.gcsafe.} = discard
method runEnded*(f: NestedCollector) {.gcsafe.} = discard

# ---------------------------------------------------------------------------
# Scenario 1: 2-level nesting with all 4 hook types
# ---------------------------------------------------------------------------

block:
  var col = NestedCollector()
  resetOutputFormatters()
  addOutputFormatter(col)
  var order: seq[string] = @[]

  spec "Outer":
    beforeAll:
      order.add("outer-beforeAll")
    afterAll:
      order.add("outer-afterAll")
    beforeEach:
      order.add("outer-beforeEach")
    afterEach:
      order.add("outer-afterEach")

    spec "Inner":
      beforeAll:
        order.add("inner-beforeAll")
      afterAll:
        order.add("inner-afterAll")
      beforeEach:
        order.add("inner-beforeEach")
      afterEach:
        order.add("inner-afterEach")

      it "first test":
        then: 1 == 1

      it "second test":
        then: 2 == 2

  resetOutputFormatters()
  doAssert not bddyHadFailure, "scenario 1: a nested spec test reported tsFailed or tsError"

  let res = col.results
  doAssert res.len == 2, "scenario 1: expected 2 results, got " & $res.len

  # Suite name must be "Outer > Inner" — the concatenation that identifies nested context.
  doAssert res[0].suiteName == "Outer > Inner", "suiteName[0]: " & res[0].suiteName
  doAssert res[1].suiteName == "Outer > Inner", "suiteName[1]: " & res[1].suiteName

  doAssert res[0].testName == "first test",  "testName[0]: " & res[0].testName
  doAssert res[0].status == tsOk,            "status[0]: " & $res[0].status
  doAssert res[1].testName == "second test", "testName[1]: " & res[1].testName
  doAssert res[1].status == tsOk,            "status[1]: " & $res[1].status

  # Hook call order:
  #   outer-beforeAll (once, before all inner tests)
  #   inner-beforeAll (once, before all inner tests)
  #   For each of the 2 tests:
  #     outer-beforeEach, inner-beforeEach, inner-afterEach, outer-afterEach
  #   inner-afterAll (once, after all inner tests)
  #   outer-afterAll (once, after all inner tests)
  let expected = @[
    "outer-beforeAll",
    "inner-beforeAll",
    "outer-beforeEach", "inner-beforeEach", "inner-afterEach", "outer-afterEach",
    "outer-beforeEach", "inner-beforeEach", "inner-afterEach", "outer-afterEach",
    "inner-afterAll",
    "outer-afterAll",
  ]
  doAssert order == expected,
    "scenario 1 hook order mismatch:\n  got:      " & $order & "\n  expected: " & $expected

# ---------------------------------------------------------------------------
# Scenario 2: 3-level nesting — guards the recursive depth behaviour
# ---------------------------------------------------------------------------

block:
  var col2 = NestedCollector()
  resetOutputFormatters()
  addOutputFormatter(col2)
  var order2: seq[string] = @[]

  spec "A":
    beforeEach: order2.add("A-be")
    afterEach:  order2.add("A-ae")
    spec "B":
      beforeEach: order2.add("B-be")
      afterEach:  order2.add("B-ae")
      spec "C":
        beforeEach: order2.add("C-be")
        afterEach:  order2.add("C-ae")
        it "deep test":
          then: 1 == 1

  resetOutputFormatters()
  doAssert not bddyHadFailure, "scenario 2: 3-level nested test reported failure"

  let res2 = col2.results
  doAssert res2.len == 1, "scenario 2: expected 1 result, got " & $res2.len
  doAssert res2[0].suiteName == "A > B > C",
    "scenario 2 suiteName: " & res2[0].suiteName
  doAssert res2[0].status == tsOk, "scenario 2 status: " & $res2[0].status

  let expected2 = @["A-be", "B-be", "C-be", "C-ae", "B-ae", "A-ae"]
  doAssert order2 == expected2,
    "scenario 2 hook order mismatch:\n  got:      " & $order2 & "\n  expected: " & $expected2

# ---------------------------------------------------------------------------
# Scenario 3: trailing top-level `it` after nested spec gets outer suite name
#   (regression test for the conductorSuiteStack save/restore fix)
# ---------------------------------------------------------------------------

block:
  var col3 = NestedCollector()
  resetOutputFormatters()
  addOutputFormatter(col3)

  spec "Outer2":
    spec "Inner2":
      it "inner":
        then: 1 == 1
    it "outer after nested":
      then: 2 == 2

  resetOutputFormatters()
  doAssert not bddyHadFailure, "scenario 3: a test reported failure"

  let res3 = col3.results
  doAssert res3.len == 2, "scenario 3: expected 2 results, got " & $res3.len
  doAssert res3[0].suiteName == "Outer2 > Inner2",
    "scenario 3 inner suiteName: " & res3[0].suiteName
  # The trailing outer it must report "Outer2", not "Outer2 > Inner2".
  doAssert res3[1].suiteName == "Outer2",
    "scenario 3 outer suiteName after nested: " & res3[1].suiteName
  doAssert res3[0].status == tsOk, "scenario 3 inner status: " & $res3[0].status
  doAssert res3[1].status == tsOk, "scenario 3 outer status: " & $res3[1].status

echo "nested spec hook ordering tests passed"
