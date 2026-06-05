## Self-hosted bddy tests for lifecycle hooks (bddy-wcc).
## Written in bddy syntax. Covers 7 scenarios:
##   1. beforeEach runs before each it
##   2. afterEach runs after each it even on failure
##   3. beforeAll runs once per spec
##   4. afterAll runs once after all its
##   5. nested spec: outer beforeEach runs before inner beforeEach
##   6. nested spec: inner afterEach runs before outer afterEach
##   7. hook execution order verified by seq[string] assertions
##
## Scenario 2 uses compile-time gorgeEx on lifecycle/test_lifecycle_fail.nim.
## Stages 1 and 2 run setup specs that populate the order logs before the
## final verification spec reads them.
##
## NOTE: gorgeEx CWD = tests/ (source file's directory on all Nim versions).
## --path:../src is explicit because nim.cfg (path="src") is not loaded from tests/.
import sequtils, strutils
import bddy

# Scenario 2: afterEach runs after each it even on failure.
# The fixture has one failing test → exits 1 and prints "afterEach count: 2".
const lifecycleFailRes =
  gorgeEx("nim c -r --path:../src lifecycle/test_lifecycle_fail.nim")

# ---------------------------------------------------------------------------
# Stage 1: basic hook order (scenarios 1, 3, 4, 7)
# Run a two-test spec with all four hooks; hooks append labels to basicLog.
# ---------------------------------------------------------------------------
var basicLog: seq[string] = @[]

spec "hook order setup":
  beforeAll:
    basicLog.add("beforeAll")

  afterAll:
    basicLog.add("afterAll")

  beforeEach:
    basicLog.add("beforeEach")

  afterEach:
    basicLog.add("afterEach")

  it "A":
    then: 1 == 1

  it "B":
    then: 2 == 2

# ---------------------------------------------------------------------------
# Stage 2: nested hook order (scenarios 5, 6)
# One nested it; each hook appends its label so ordering is observable.
# ---------------------------------------------------------------------------
var nestedLog: seq[string] = @[]

spec "nested hook order setup":
  beforeEach:
    nestedLog.add("outer-beforeEach")

  afterEach:
    nestedLog.add("outer-afterEach")

  spec "inner":
    beforeEach:
      nestedLog.add("inner-beforeEach")

    afterEach:
      nestedLog.add("inner-afterEach")

    it "nested test":
      then: 1 == 1

# ---------------------------------------------------------------------------
# Stage 3: verification spec — all 7 scenarios in bddy syntax.
# Must run after stages 1 and 2 so the logs are fully populated.
# ---------------------------------------------------------------------------
spec "lifecycle hooks":
  # (1) beforeEach runs before each it — two tests → two "beforeEach" entries
  it "beforeEach runs before each it":
    then:
      basicLog.count("beforeEach") == 2

  # (2) afterEach runs after each it even on failure; afterAll also fires
  it "afterEach runs after each it even on failure":
    then:
      lifecycleFailRes.exitCode == 1
      lifecycleFailRes.output.contains("afterEach count: 2")
      lifecycleFailRes.output.contains("afterAll ran")

  # (3) beforeAll runs exactly once per spec
  it "beforeAll runs exactly once":
    then:
      basicLog.count("beforeAll") == 1

  # (4) afterAll runs exactly once after all its
  it "afterAll runs exactly once":
    then:
      basicLog.count("afterAll") == 1

  # (5) nested spec: outer beforeEach fires before inner beforeEach
  it "nested: outer beforeEach fires before inner beforeEach":
    then:
      nestedLog[0] == "outer-beforeEach"
      nestedLog[1] == "inner-beforeEach"

  # (6) nested spec: inner afterEach fires before outer afterEach
  it "nested: inner afterEach fires before outer afterEach":
    then:
      nestedLog[2] == "inner-afterEach"
      nestedLog[3] == "outer-afterEach"

  # (7) full nested hook sequence — authoritative ordering check for stage 2.
  # Scenarios 5/6 above are readable per-property probes; this pins the complete order.
  it "nested hook sequence matches expected order":
    given:
      let expectedNested = @["outer-beforeEach", "inner-beforeEach",
                             "inner-afterEach",  "outer-afterEach"]
    then:
      nestedLog == expectedNested

  # Authoritative ordering check for stage 1.
  # Scenarios 1/3/4 above are readable per-property probes of this sequence.
  it "hook execution order matches expected sequence":
    given:
      let expected = @["beforeAll",
                       "beforeEach", "afterEach",
                       "beforeEach", "afterEach",
                       "afterAll"]
    then:
      basicLog == expected
