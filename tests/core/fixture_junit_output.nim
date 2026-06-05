## Fixture: JUnit XML output (bddy-g53 scenarios 1, 4).
## Compile with -d:bddyJunit:core/junit_out.xml (path relative to the CWD
## when the binary runs, i.e. tests/ when invoked via gorgeEx).
## One passing test + one skipped test. Exits 0.
import bddy

spec "junit output fixture":
  it "passing test":
    then:
      1 == 1

  it "skipped test":
    skip("pending")
