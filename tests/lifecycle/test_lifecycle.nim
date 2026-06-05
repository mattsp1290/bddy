## Tests for beforeAll/afterAll/beforeEach/afterEach lifecycle hooks (bddy-07i).
## Verifies: hooks run at the correct time, in the correct order, exactly once/each.
import bddy

type LifecycleCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: LifecycleCollector, r: TestResult) {.gcsafe.} =
  f.results.add(r)
method suiteStarted*(f: LifecycleCollector, name: string) {.gcsafe.} = discard
method suiteEnded*(f: LifecycleCollector) {.gcsafe.} = discard
method runEnded*(f: LifecycleCollector) {.gcsafe.} = discard

var col = LifecycleCollector()
resetOutputFormatters()
addOutputFormatter(col)

# Shared counters (module scope so hooks can mutate them)
var beforeAllCount = 0
var afterAllCount  = 0
var beforeEachLog: seq[string] = @[]
var afterEachLog:  seq[string] = @[]

# -----------------------------------------------------------
# Suite 1: all four hooks present
# -----------------------------------------------------------
spec "lifecycle all hooks":
  beforeAll:
    beforeAllCount += 1

  afterAll:
    afterAllCount += 1

  beforeEach:
    beforeEachLog.add("before")

  afterEach:
    afterEachLog.add("after")

  it "test one":
    then:
      1 == 1

  it "test two":
    then:
      2 == 2

  it "test three":
    then:
      3 == 3

doAssert col.results.len == 3, "expected 3 results, got " & $col.results.len
for r in col.results:
  doAssert r.status == tsOk, "expected tsOk, got " & $r.status & " for " & r.testName

# beforeAll ran exactly once
doAssert beforeAllCount == 1, "beforeAll count: expected 1, got " & $beforeAllCount

# afterAll ran exactly once (after all tests in the spec block)
doAssert afterAllCount == 1, "afterAll count: expected 1, got " & $afterAllCount

# beforeEach ran once per test
doAssert beforeEachLog.len == 3, "beforeEach count: expected 3, got " & $beforeEachLog.len

# afterEach ran once per test
doAssert afterEachLog.len == 3, "afterEach count: expected 3, got " & $afterEachLog.len

# -----------------------------------------------------------
# Suite 2: beforeEach isolates state per test
# -----------------------------------------------------------

var col2 = LifecycleCollector()
resetOutputFormatters()
addOutputFormatter(col2)

var perTestValue = 0

spec "beforeEach isolation":
  beforeEach:
    perTestValue = 10

  it "first test sees 10":
    perTestValue += 1
    then:
      perTestValue == 11

  it "second test also sees 10 (not 11)":
    then:
      perTestValue == 10

doAssert col2.results.len == 2, "expected 2 results, got " & $col2.results.len
for r in col2.results:
  doAssert r.status == tsOk, "isolation suite: " & $r.status & " for " & r.testName

# -----------------------------------------------------------
# Suite 3: afterEach runs even when test is skipped
# -----------------------------------------------------------

var col3 = LifecycleCollector()
resetOutputFormatters()
addOutputFormatter(col3)

var afterEachSkipLog: seq[string] = @[]

spec "afterEach on skip":
  afterEach:
    afterEachSkipLog.add("cleaned")

  it "normal test":
    then:
      1 == 1

  it "skipped test":
    skip()

doAssert col3.results.len == 2, "expected 2 results in skip suite, got " & $col3.results.len
doAssert col3.results[0].status == tsOk,      "first test should be ok"
doAssert col3.results[1].status == tsSkipped, "second test should be skipped"
doAssert afterEachSkipLog.len == 2, "afterEach should run for both tests, got " & $afterEachSkipLog.len

# -----------------------------------------------------------
# Suite 4: beforeAll runs before the first test, afterAll after the last
# -----------------------------------------------------------

var col4 = LifecycleCollector()
resetOutputFormatters()
addOutputFormatter(col4)

var orderLog: seq[string] = @[]

spec "ordering":
  beforeAll:
    orderLog.add("beforeAll")

  afterAll:
    orderLog.add("afterAll")

  beforeEach:
    orderLog.add("beforeEach")

  afterEach:
    orderLog.add("afterEach")

  it "test A":
    then:
      1 == 1

  it "test B":
    then:
      2 == 2

doAssert col4.results.len == 2, "expected 2 ordering results, got " & $col4.results.len

# Expected order: beforeAll, beforeEach, afterEach, beforeEach, afterEach, afterAll
let expectedOrder = @["beforeAll", "beforeEach", "afterEach",
                      "beforeEach", "afterEach", "afterAll"]
doAssert orderLog == expectedOrder,
  "ordering mismatch:\n  got: " & $orderLog & "\n  want: " & $expectedOrder

# -----------------------------------------------------------
# Suite 5: hooks work with xit
# -----------------------------------------------------------

var col5 = LifecycleCollector()
resetOutputFormatters()
addOutputFormatter(col5)

var xitBeforeEachCount = 0
var xitAfterEachCount  = 0

spec "hooks with xit":
  beforeEach:
    xitBeforeEachCount += 1

  afterEach:
    xitAfterEachCount += 1

  xit "pending test":
    discard

  it "normal test":
    then:
      1 == 1

doAssert col5.results.len == 2, "expected 2 results in xit suite, got " & $col5.results.len
doAssert col5.results[0].status == tsSkipped, "xit should be tsSkipped"
doAssert col5.results[1].status == tsOk,      "normal test should be tsOk"
doAssert xitBeforeEachCount == 2, "beforeEach should run for xit too, got " & $xitBeforeEachCount
doAssert xitAfterEachCount == 2,  "afterEach should run for xit too, got " & $xitAfterEachCount

resetOutputFormatters()
echo "all lifecycle tests passed"
