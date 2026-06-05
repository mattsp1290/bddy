## Self-hosted bddy tests for output formatters (bddy-g53).
## Written in bddy syntax. Covers 5 scenarios:
##   1. JUnit XML is written when -d:bddyJunit=path and contains correct structure
##   2. TAP output when -d:bddyTap contains plan line and ok/not ok lines
##   3. ConsoleFormatter emits failure lines in check-style format
##   4. Skipped tests appear in JUnit XML with a "skipped" element
##   5. Process exits 1 when any test fails
##
## Scenarios 1-5 use compile-time gorgeEx to compile+run fixture files.
## gorgeEx CWD = tests/ (source file directory). --path:../src resolves bddy.
## This file exits 0.
import strutils
import bddy

# (3,5) Console failure output and exit-code-1 contract — reuse existing fixture
const consoleFailRes = gorgeEx("nim c -r --path:../src core/fixture_fail_then.nim")

# (2) TAP output: compile with -d:bddyTap, two passing tests
const tapRes = gorgeEx(
  "nim c -r --path:../src -d:bddyTap core/fixture_tap_output.nim")

# (1,4) JUnit XML: compile+run fixture, then cat the generated XML file.
# The -d:bddyJunit:core/junit_out.xml value is relative to the binary's CWD (tests/).
# The shell && ensures cat runs only after the binary exits and the file is written.
const junitRes = gorgeEx(
  "sh -c 'nim c -r --path:../src " &
  "\"-d:bddyJunit:core/junit_out.xml\" " &
  "core/fixture_junit_output.nim && cat core/junit_out.xml'")

spec "output formatters":
  # (3) ConsoleFormatter emits check-style failure line ("Check failed: expr")
  it "ConsoleFormatter emits check-style failure message":
    then:
      consoleFailRes.exitCode == 1
      consoleFailRes.output.contains("Check failed")

  # (5) Process exits 1 when any test fails
  it "process exits 1 when a test fails":
    then:
      consoleFailRes.exitCode == 1

  # (2) TAP formatter emits plan line and ok lines
  it "TAP formatter emits plan line and ok lines":
    then:
      tapRes.exitCode == 0
      tapRes.output.contains("TAP version 13")
      tapRes.output.contains("1..2")
      tapRes.output.contains("ok 1")
      tapRes.output.contains("ok 2")

  # (1) JUnit XML produced with correct root element structure
  it "JUnit XML contains testsuites root element":
    then:
      junitRes.exitCode == 0
      junitRes.output.contains("<testsuites")
      junitRes.output.contains("<testsuite")
      junitRes.output.contains("</testsuites>")

  # (4) Skipped test appears in JUnit XML with a <skipped> element.
  # Must use "<skipped" (the element opener) not just "skipped" — the latter
  # also matches the always-present skipped="N" count attribute (even when 0).
  it "Skipped test appears in JUnit XML with skipped element":
    then:
      junitRes.output.contains("<skipped")
