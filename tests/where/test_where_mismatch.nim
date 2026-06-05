## Compile-failure test: where: table with mismatched column count
## must produce a compile-time error. Checked via gorgeEx in the nimble task.
import macros
import bddy/where

macro badTable(body: untyped) = discard parseWhereTable(body)

badTable:
  a | b
  1 | 2 | 3   # 3 columns, but header has 2
