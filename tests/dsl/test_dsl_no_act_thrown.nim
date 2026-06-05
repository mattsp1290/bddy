## Compile-failure test: thrown() without act: must be a compile-time error.
## This file is expected to fail compilation. Checked via gorgeEx in the nimble task.
import bddy

spec "no-act thrown compile error":
  it "thrown without act: is a compile error":
    then:
      thrown(KeyError)  # no act: block — should trigger macros.error
