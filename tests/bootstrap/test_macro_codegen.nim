## Bootstrap tests for it macro and block dispatch (bddy-85d).
## Verifies macro codegen behavior using a minimal custom collector + plain doAssert.
## All tests in this file pass or skip — no intentional failures.

import bddy

type MacroTestCollector = ref object of OutputFormatter
  results: seq[TestResult]

method testEnded*(f: MacroTestCollector, r: TestResult) {.gcsafe.} =
  f.results.add(r)
method suiteStarted*(f: MacroTestCollector, name: string) {.gcsafe.} = discard
method suiteEnded*(f: MacroTestCollector) {.gcsafe.} = discard
method runEnded*(f: MacroTestCollector) {.gcsafe.} = discard

var col = MacroTestCollector()
resetOutputFormatters()
addOutputFormatter(col)

var cleanupRan = false  # set by cleanup: block; checked after spec

spec "macro codegen bootstrap":
  # (1) given: vars are in scope for then:
  it "given vars accessible in then":
    given:
      let x = 42
    then:
      x == 42

  # (2) multiple given: vars share scope
  it "multiple given vars in scope":
    given:
      let a = 10
      let b = 20
    then:
      a + b == 30

  # (3) also: after then: applies power-assert transform (passing case)
  it "also after then power-asserts passing":
    given:
      let y = 5
    act:
      discard
    then:
      y == 5
    also:
      y * y == 25

  # (4) also: after given: is plain setup, not power-asserted
  it "also after given is plain setup":
    given:
      var z = 1
    also:
      z = 99
    then:
      z == 99

  # (5) cleanup: block executes (even without failure; "even on failure" is
  #     tested in tests/dsl/test_dsl_cleanup.nim). Module-level cleanupRan
  #     is set inside cleanup: and checked via doAssert after the spec.
  it "cleanup block executes":
    cleanup:
      cleanupRan = true
    then:
      1 == 1

  # (6) verify: label compiles and runs power-assert
  it "verify compiles and runs":
    given:
      let v = 7
    verify:
      v == 7

  # (7) assert: alias compiles and runs power-assert
  it "assert compiles and runs":
    given:
      let v = 8
    assert:
      v == 8

  # (8) xit compiles and produces tsSkipped
  xit "xit compiles and skips":
    then:
      true

resetOutputFormatters()

let res = col.results
doAssert res.len == 8, "expected 8 results, got " & $res.len

doAssert res[0].testName == "given vars accessible in then"
doAssert res[0].status == tsOk, "status[0]: " & $res[0].status

doAssert res[1].testName == "multiple given vars in scope"
doAssert res[1].status == tsOk, "status[1]: " & $res[1].status

doAssert res[2].testName == "also after then power-asserts passing"
doAssert res[2].status == tsOk, "status[2]: " & $res[2].status

doAssert res[3].testName == "also after given is plain setup"
doAssert res[3].status == tsOk, "status[3]: " & $res[3].status

doAssert res[4].testName == "cleanup block executes"
doAssert res[4].status == tsOk, "status[4]: " & $res[4].status
doAssert cleanupRan, "cleanup: block did not execute"

doAssert res[5].testName == "verify compiles and runs"
doAssert res[5].status == tsOk, "status[5]: " & $res[5].status

doAssert res[6].testName == "assert compiles and runs"
doAssert res[6].status == tsOk, "status[6]: " & $res[6].status

doAssert res[7].testName == "xit compiles and skips"
doAssert res[7].status == tsSkipped, "status[7]: " & $res[7].status

echo "macro codegen bootstrap tests passed"
