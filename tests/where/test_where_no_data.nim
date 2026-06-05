## Compile-failure test: where: table with only a header (no data rows)
## must produce a compile-time error. Checked via gorgeEx in the nimble task.
import macros
import bddy/where

macro badTable(body: untyped) = discard parseWhereTable(body)

badTable:
  a | b      # header only — no data rows
