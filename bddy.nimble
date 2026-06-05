# Package

version       = "0.1.0"
author        = "Matt Spurlin"
description   = "Spock-inspired BDD testing framework for Nim"
license       = "MIT"
srcDir        = "src"

# Dependencies

requires "nim >= 2.0.0"

# Tasks

task test, "Run the test suite":
  # TODO: replace with a glob runner (e.g. `nimble test` or a helper script)
  # once more test files exist under tests/; currently runs only the bootstrap smoke test.
  # Test files must follow the test_*.nim naming convention to be caught by .gitignore.
  exec "nim c -r tests/bootstrap/test_bootstrap.nim"

task docs, "Generate HTML documentation":
  exec "nim doc --project --index:on --outdir:htmldocs src/bddy.nim"
