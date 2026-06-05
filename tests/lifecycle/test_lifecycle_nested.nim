## Nested spec hook ordering tests (bddy-d7j).
## Verifies that when a spec is nested inside another spec:
##   - beforeAll/beforeEach fire outermost-first
##   - afterAll/afterEach fire innermost-first (RSpec/Jasmine convention)
##   - Suite name is concatenated as "Outer > Inner"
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
doAssert not bddyHadFailure, "a nested spec test reported tsFailed or tsError"

let res = col.results
doAssert res.len == 2, "expected 2 results, got " & $res.len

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
doAssert order == expected, "hook order mismatch:\n  got:      " & $order & "\n  expected: " & $expected

echo "nested spec hook ordering tests passed"
