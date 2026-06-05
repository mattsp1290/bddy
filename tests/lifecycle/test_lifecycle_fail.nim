## Fixture for testing that afterAll/afterEach run even on test failure (bddy-07i).
## This binary deliberately has a failing test → exits 1.
## Run via gorgeEx; check exit code == 1 and stdout contains hook-ran messages.
import bddy

var afterAllRan = false
var afterEachRunCount = 0

spec "hooks on failure":
  afterAll:
    afterAllRan = true

  afterEach:
    afterEachRunCount += 1

  it "failing test":
    then:
      1 == 2

  it "passing test":
    then:
      1 == 1

if afterAllRan:
  echo "afterAll ran"
echo "afterEach count: " & $afterEachRunCount
