## Should FAIL to compile: thrown() inside verify: block (bddy-70m).
import bddy

spec "thrown in verify":
  it "thrown inside verify":
    verify:
      thrown(ValueError)
