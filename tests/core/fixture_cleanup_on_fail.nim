## Fixture: cleanup: executes even when test fails (bddy-4du scenario 7).
## The then: fails → tsFailed, then cleanup: runs → prints CLEANUP_RAN.
## Exits 1 due to test failure.
import bddy

spec "cleanup on fail fixture":
  it "cleanup runs after failure":
    then:
      1 == 2
    cleanup:
      echo "CLEANUP_RAN"
