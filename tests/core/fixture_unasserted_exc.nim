## Fixture: unasserted exception → tsError (bddy-4du scenario 5).
## act: raises but there is no then: with thrown() to consume it.
## bddyCaughtExc stays set → re-raise → tsError. Exits 1.
import bddy

spec "unasserted exc fixture":
  it "unasserted exception":
    act:
      raise newException(KeyError, "boom")
