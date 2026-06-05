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
  exec "nim c --path:src -r tests/bootstrap/test_bootstrap.nim"

task docs, "Generate HTML documentation":
  exec "nim doc --project --index:on --outdir:htmldocs src/bddy.nim"
