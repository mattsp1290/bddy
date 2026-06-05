## Bootstrap test: verifies bddy can be imported and core types/registry are usable.

import bddy

echo "bddy imported successfully"

# core types
doAssert TestResult(status: tsFailed).status == tsFailed
doAssert AssertionCapture(source: "x", value: "1").value == "1"

# formatter registry add/remove/reset logic
resetOutputFormatters()  # clear ConsoleFormatter auto-registered by bddy.nim
let f1 = OutputFormatter()
let f2 = OutputFormatter()
doAssert outputFormatterCount() == 0
addOutputFormatter(f1)
doAssert outputFormatterCount() == 1
addOutputFormatter(f2)
doAssert outputFormatterCount() == 2
delOutputFormatter(f1)
doAssert outputFormatterCount() == 1
resetOutputFormatters()
doAssert outputFormatterCount() == 0

# nil guard: adding nil is a no-op
addOutputFormatter(nil)
doAssert outputFormatterCount() == 0

# virtual dispatch: overridden method fires through base reference
type CountingFormatter = ref object of OutputFormatter
  startCount: int

method testStarted*(f: CountingFormatter, testName: string) {.gcsafe.} =
  inc f.startCount

let cf = CountingFormatter()
let base: OutputFormatter = cf
base.testStarted("smoke")
doAssert cf.startCount == 1
