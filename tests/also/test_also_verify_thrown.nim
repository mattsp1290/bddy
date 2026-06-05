## Should FAIL to compile: thrown() in also: after verify: (bddy-r1q).
## verify: has no exception seam; thrown()/notThrown() there are always degenerate.
import bddy

spec "also after verify thrown":
  it "thrown in also after verify":
    verify:
      1 == 1
    also:
      thrown(ValueError)
