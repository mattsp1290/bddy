## Should FAIL to compile: verify: + act: in same it test (bddy-70m).
import bddy

spec "conflict":
  it "verify with act":
    act:
      discard
    verify:
      1 == 1
