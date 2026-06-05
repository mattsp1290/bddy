## bddy — Spock-inspired BDD testing framework for Nim
##
## Import this module to get all public bddy symbols.

import bddy/types
import bddy/exceptions
import bddy/runner
import bddy/transform
import bddy/lifecycle
import bddy/dsl
import bddy/skip
import bddy/formatters/console
import bddy/formatters/junit
import bddy/formatters/tap

export types
export exceptions
export runner
export transform
export lifecycle
export dsl
export skip
export console
export junit
export tap

# Auto-register ConsoleFormatter unless TAP is active (stdout conflict).
# When -d:bddyTap is set, tap.nim already auto-registers TapFormatter to stdout;
# registering ConsoleFormatter on top would corrupt TAP stream parsing.
when not defined(bddyTap):
  addOutputFormatter(newConsoleFormatter())
