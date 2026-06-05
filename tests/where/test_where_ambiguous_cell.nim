## Compile-failure test: unparenthesized expression cell in a multi-column table
## must produce a compile-time error. Checked via gorgeEx in the nimble task.
## `a + b | c` parses as (a+b)|c, yielding 2 cells; the `a+b` cell is an
## ambiguous infix and must be written as `(a + b) | c`.
import macros
import bddy/where

macro badTable(body: untyped) = discard parseWhereTable(body)

badTable:
  x | y
  a + b | c   # a+b is an unparenthesized expression cell — must error
