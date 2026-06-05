# config.nims — project-level NimScript configuration.
# bddy is a pure stdlib macro library; no mandatory compiler flags are required.
# Users compile with standard Nim flags (--mm:orc is recommended for Nim 2.x).
#
# Optional: gcov/lcov coverage pipeline
#   nim c --debugger:native --passC:--coverage --passL:--coverage src/bddy.nim
#
# Optional: release build
#   nim c -d:release src/bddy.nim
