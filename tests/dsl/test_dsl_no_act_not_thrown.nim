## Compile-failure test: notThrown() without act: must be a compile-time error.
## This file is expected to fail compilation. Checked via gorgeEx in the nimble task.
import bddy

spec "no-act notThrown compile error":
  it "notThrown without act: is a compile error":
    then:
      notThrown(KeyError)  # no act: block — should trigger macros.error
