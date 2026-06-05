## Self-hosted bddy tests for core DSL features (bddy-4du).
## Written entirely in bddy syntax. Covers 9 scenarios:
##   1. given/act/then with passing assertions
##   2. failing then: emits power-assert message   (compile-time gorgeEx fixture)
##   3. thrown(T) catches right type, returns ref T
##   4. notThrown(T) passes when no exception
##   5. unasserted exception → tsError              (compile-time gorgeEx fixture)
##   6. verify:/assert: for pure expressions
##   7. cleanup: runs after failure                 (compile-time gorgeEx fixture)
##   8. also: after then: is power-asserted (passing)
##   9. also: after given: runs as setup code (assignment visible in then:)
##
## Scenarios 2, 5, 7 use compile-time gorgeEx to run failure fixtures and
## check exit code + output. The constants are referenced inside spec/it blocks
## so all nine scenarios are covered in bddy syntax. This file exits 0.
##
## NOTE: gorgeEx CWD = the source file's directory (tests/) on all Nim versions.
## The const declarations below spawn three sub-compilations on every compilation
## of this file (including `nim doc` passes). --path:../src is explicit because
## the project's nim.cfg (path="src") is not loaded from the tests/ CWD.
import strutils
import bddy

const failThenRes =
  gorgeEx("nim c -r --path:../src core/fixture_fail_then.nim")
const unassertedExcRes =
  gorgeEx("nim c -r --path:../src core/fixture_unasserted_exc.nim")
const cleanupFailRes =
  gorgeEx("nim c -r --path:../src core/fixture_cleanup_on_fail.nim")

spec "core DSL":
  # (1) basic given/act/then with passing assertions
  it "given/act/then with passing assertion":
    given:
      let x = 42
    act:
      discard
    then:
      x == 42

  # (2) failing then: emits correct power-assert message
  it "failing then: exits 1 and emits power-assert message":
    then:
      failThenRes.exitCode == 1
      failThenRes.output.contains("Check failed")

  # (3) thrown(T) catches the right exception type and returns ref T
  it "thrown catches exception type and returns ref T":
    act:
      raise newException(KeyError, "missing key")
    then:
      let e = thrown(KeyError)
      e != nil  # explicit: thrown() binds or raises; nil would be a bug
      e.msg == "missing key"

  # (4) notThrown(T) passes when no exception raised
  it "notThrown passes when no exception raised":
    act:
      discard
    then:
      notThrown(KeyError)

  # (5) unasserted exception → tsError, exits 1
  # Checking output (not just exit code) guards against a compile failure masquerading
  # as a runtime failure — a compile error also exits 1 but never emits "[ERROR]".
  it "unasserted exception exits 1 with tsError output":
    then:
      unassertedExcRes.exitCode == 1
      unassertedExcRes.output.contains("[ERROR]")

  # (6) verify:/assert: blocks work for pure expressions (one block per test)
  it "verify works for pure expressions":
    given:
      let v = 7
    verify:
      v == 7

  # assert: is the bddy block DSL label (not system.assert); both are aliases for then:
  it "assert works for pure expressions":
    given:
      let v = 8
    assert:
      v * v == 64

  # (7) cleanup: runs after failure — fixture exits 1 with CLEANUP_RAN in output
  it "cleanup runs after failure: fixture exits 1 with CLEANUP_RAN":
    then:
      cleanupFailRes.exitCode == 1
      cleanupFailRes.output.contains("CLEANUP_RAN")

  # (8) also: after then: is power-asserted (passing case)
  it "also after then: is power-asserted":
    given:
      let y = 5
    then:
      y == 5
    also:
      y * y == 25

  # (9) also: after given: runs as setup code; the assignment is visible in then:
  # NOTE: nnkAsgn nodes pass through the power-assert transformer unchanged, so this
  # test cannot discriminate "plain setup" from "power-asserted" at the assignment level.
  # It verifies that also: executes and mutates state visible to then: — a true
  # mode-discrimination test (using an expression that differs between modes) is tracked
  # as a follow-up in the bddy issue tracker.
  it "also after given: assignment is visible in then:":
    given:
      var z = 1
    also:
      z = 99
    then:
      z == 99
