## Fixture: TAP formatter output (bddy-g53 scenario 2).
## Compile with -d:bddyTap. Two passing tests → TAP plan 1..2, two ok lines.
## Exits 0.
import bddy

spec "tap output fixture":
  it "first passing test":
    then:
      1 + 1 == 2

  it "second passing test":
    then:
      "hello".len == 5
