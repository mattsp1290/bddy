## Bootstrap test: verifies bddy can be imported and core types are usable.

import bddy

echo "bddy imported successfully"
doAssert TestResult(status: tsFailed).status == tsFailed
doAssert AssertionCapture(source: "x", value: "1").value == "1"
