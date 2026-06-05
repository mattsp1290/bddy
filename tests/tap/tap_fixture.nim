## Integration fixture for TAP formatter (bddy-esc).
## Run with: nim c -d:bddyTap -r tests/tap/tap_fixture.nim
## The -d:bddyTap flag auto-registers TapFormatter to stdout at import time.
## With -d:bddyTap, the when-guard in bddy.nim suppresses Console auto-registration,
## so stdout is pure TAP 13.
## Exits 1 because the "broken" test fails (bddyHadFailure → setProgramResult).
import bddy

spec "arithmetic":
  it "addition":
    then:
      1 + 1 == 2

  it "broken":
    then:
      1 == 2
