## Compile-warning test: unknown column name after # emits a compile-time warning.
## Checked via gorgeEx in the nimble task — compilation succeeds but warning appears.
import bddy

spec "unknown column warning":
  it "test #unknown val=#x":
    where:
      x
      1
      2
