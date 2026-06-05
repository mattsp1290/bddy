## Fixture: failing then: emits power-assert message (bddy-4du scenario 2).
## This binary exits 1. Run via gorgeEx; verify exit code == 1 and
## output contains "Check failed".
import bddy

spec "fail fixture":
  it "failing assertion":
    given:
      let x = 5
    then:
      x == 99
