# bddy

Spock-inspired BDD testing framework for Nim. Write expressive, readable tests with a structured `given/act/then` vocabulary, data-driven tables, lifecycle hooks, and multiple output formatters.

## Installation

```bash
# Install from Nimble (once published)
nimble install bddy

# Or pin to this repo directly
nimble install https://github.com/mattsp1290/bddy
```

Requires Nim 2.0.0 or later.

### Basic import

```nim
import bddy
```

Importing `bddy` auto-registers a `ConsoleFormatter` to stdout unless `-d:bddyTap` is set.

---

## Quick start

```nim
import bddy

spec "Calculator":
  it "adds two integers":
    given:
      let a = 3
      let b = 4
    verify:
      a + b == 7
```

Run with:

```bash
nim c -r mytest.nim
```

---

## Block vocabulary

| Block | Purpose |
|---|---|
| `spec` | Declares a test suite. Suites can be nested. |
| `it` | Declares a single test case. |
| `xit` | Marks a test as pending/skipped. Body is still type-checked at compile time. |
| `given` | Setup block — vars are in scope for all subsequent blocks including `cleanup`. Any variable that must be read after `act:` (in `then:` or `cleanup:`) **must be declared here**; vars declared inside `act:` are scoped to its exception-capture try and are not visible to later blocks. |
| `act` | Code-under-test block. Exceptions are captured for `thrown`/`notThrown`; first exception wins. Declare cross-phase vars in `given:`, not here. |
| `then` | Assertion block. All statements are power-asserted. Requires a separate `act` for `thrown`/`notThrown`. |
| `verify` / `assert` | Combined act+then shorthand for pure-function testing. Mutually exclusive with `act`/`then`. `thrown`/`notThrown` are not allowed (no exception seam). |
| `also` | Continuation block. Inherits the mode of the most recent mode-setting block (`given`, `act`, `then`, or `verify`). |
| `cleanup` | Teardown block. Runs in a `finally`-equivalent after `then`/`verify`; always executes even if assertions fail. Vars declared in `given` are visible here; `act`/`then` vars are not. |
| `where` | Pipe-table for data-driven tests. Each data row generates an independent test case. |

### `verify`/`assert` vs `act`/`then`

Use `verify`/`assert` for pure functions (no side effects, no exceptions expected):

```nim
it "hypotenuse of 3-4-5 triangle":
  verify:
    hypotenuse(3.0, 4.0) == 5.0
```

Use `act`/`then` when you need to test exception behavior or mutate state:

```nim
it "pop on empty stack raises IndexDefect":
  given:
    var s = Stack[int]()
  act:
    discard s.pop()
  then:
    thrown(IndexDefect)
```

### `also` continuation

`also` appends to the preceding block's mode. Use it to break a long setup or assertion section into readable segments:

```nim
it "multi-step setup":
  given:
    var db = openTestDb()
    var users: seq[string]    # declared in given: so it is visible in then: and also:
  also:
    db.seed(@["alice", "bob"])   # still plain setup
  act:
    users = db.list()         # assign (not redeclare) — let/var in act: are not visible after
  then:
    users.len == 2
  also:
    users[0] == "alice"         # still power-asserted
```

---

## `thrown` and `notThrown`

`thrown(T)` and `notThrown(T)` are only valid inside a `then` block that follows an `act` block. Using them without `act` is a **compile-time error**.

```nim
it "pop on empty stack raises IndexDefect":
  given:
    var s = Stack[int]()
  act:
    discard s.pop()
  then:
    thrown(IndexDefect)      # passes if IndexDefect was raised in act:

it "pop on non-empty stack does not raise":
  given:
    var s = Stack[int]()
    s.push(99)
  act:
    discard s.pop()
  then:
    notThrown(IndexDefect)   # passes if IndexDefect was NOT raised in act:
```

> `thrown`/`notThrown` cannot be used inside `verify`/`assert` blocks because those blocks fuse act and then into a single expression — there is no exception seam to check.

---

## Data-driven tests with `where`

`where` generates one independent test case per data row. Column names become `let` bindings in scope before `given`.

```nim
spec "fizzbuzz":
  it "fizzbuzz(#n) == #expected":
    verify:
      fizzbuzz(n) == expected
    where:
      n  | expected
      1  | "1"
      3  | "Fizz"
      5  | "Buzz"
      15 | "FizzBuzz"
```

The `#colName` pattern in the test name is interpolated with each row's value at macro expansion time using `repr`, so string cells appear quoted (`"Fizz"`, not `Fizz`). `##` escapes to a literal `#`. Each generated test case also gets a `[i]` row-index suffix to keep names unique (e.g. `fizzbuzz(3) == "Fizz" [1]`).

### Operator precedence in `where` cells

`|` in Nim is at the **additive precedence level** (same as `+` and `-`). This means a bare operator on the right side of `|` absorbs it:

```nim
# WRONG — parses as (a | b) < c, collapsing two cells into one ambiguous expression
a | b < c | expected

# RIGHT — parenthesize any cell that uses a bare operator with precedence <= |
a | (b < c) | expected
```

**Operators that require parenthesization** when they appear to the right of a `|`:

`+`, `-`, `&`, `==`, `<`, `<=`, `>`, `>=`, `!=`, `and`, `or`, `xor`, and any custom operator at or below additive precedence.

bddy detects ambiguous cells and reports a **compile-time error** so the problem is never silently swallowed.

---

## `it`/`sequtils` identifier shadowing

`sequtils` exports `it` as a loop variable for `mapIt`, `filterIt`, `allIt`, `anyIt`, etc. Because bddy also exports `it` as a macro, using both in the same module requires care.

Inside `it` test bodies, `sequtils`' `it` wins **lexically inside those calls** — `mapIt`/`filterIt` work correctly:

```nim
import bddy, sequtils

spec "sequtils compatibility":
  it "mapIt works inside test body":
    given:
      let words = @["spock", "rspec", "bddy"]
    verify:
      words.mapIt(it.len) == @[5, 5, 4]   # sequtils' `it` scoping wins inside mapIt
```

No special annotation is required. The name resolution is purely lexical and handled by Nim's scoping rules.

---

## Lifecycle hooks

Hooks apply to all `it` blocks inside their enclosing `spec`. Nested `spec` hooks run outer-before-inner (setup) and inner-before-outer (teardown).

```nim
# Requires a module-level declaration — see examples/lifecycle.nim for full type/proc definitions:
# type Cache = object ...
# var cache: Cache

spec "Cache with lifecycle hooks":
  beforeAll:
    cache = Cache()       # runs once before the first test

  afterAll:
    cache = Cache()       # runs once after the last test

  beforeEach:
    cache.clear()         # runs before every test

  afterEach:
    discard               # runs after every test

  it "cache starts empty":
    then:
      cache.len == 0
```

`afterAll` and `afterEach` run even when a test fails.

---

## Compile-time defines

| Define | Values | Effect |
|---|---|---|
| `-d:bddyColor=auto` | `auto` (default), `on`, `off` | Console output color. `auto` uses TTY detection; `on` forces ANSI codes; `off` disables them. |
| `-d:bddyJunit=/path/to/output.xml` | file path string | Write JUnit XML to the given path at run end. Auto-registers `JUnitFormatter`. |
| `-d:bddyTap` | flag (no value) | Write TAP 13 output to stdout. Auto-registers `TapFormatter`; suppresses the default `ConsoleFormatter` to avoid a stdout conflict. |

### Using JUnit alongside console output

```bash
nim c -r -d:bddyJunit=test-results.xml mytest.nim
```

Both `ConsoleFormatter` (human-readable) and `JUnitFormatter` (XML) are active simultaneously.

### Using TAP output

```bash
nim c -r -d:bddyTap mytest.nim
```

Produces a pure TAP 13 stream on stdout with a plan line, `ok`/`not ok` test lines, and YAML diagnostic blocks for failures.

---

## Code coverage

bddy tests are compiled Nim binaries, so you can instrument them with gcov/lcov via the C backend.

### Compile with coverage instrumentation

Redirect the nimcache to a known local path so lcov can find the `.gcno`/`.gcda` files (Nim writes them into the nimcache, not the working directory):

```bash
nim c \
  --debugger:native \
  --passC:--coverage \
  --passL:--coverage \
  --nimcache:./nimcache \
  -r mytest.nim
```

### Generate an HTML report with lcov

```bash
# Collect coverage data from the nimcache
lcov --capture --directory ./nimcache --output-file coverage.info

# Remove system/Nim stdlib noise
lcov --remove coverage.info '/usr/*' '*/nimcache/*' --output-file coverage.info

# Generate HTML
genhtml coverage.info --output-directory coverage-html
open coverage-html/index.html
```

See the [nim-code-coverage guide](https://hookrace.net/blog/nim-code-coverage/) for the full pipeline, including gcov intermediate files and alternative tools like `gcovr`.

---

## CI integration

### GitHub Actions (dorny/test-reporter)

Nim is not preinstalled on GitHub Actions runners; add a toolchain step. Pin action SHAs to match supply-chain policy (replace `<sha>` with the commit SHA for the version you want):

```yaml
- name: Setup Nim
  uses: jiro4989/setup-nim-action@<sha>  # e.g. cb1fc1270b117457dd0d9f610ec981fad3369cec for v2.3.0
  with:
    nim-version: '2.0.0'
    repo-token: ${{ secrets.GITHUB_TOKEN }}

- name: Run tests and produce JUnit report
  run: nim c -r -d:bddyJunit=test-results.xml tests/mytest.nim

- name: Upload test results artifact
  uses: actions/upload-artifact@<sha>  # e.g. ea165f8d65b6e75b540449e92b4886f43607fa02 for v4.6.2
  if: ${{ !cancelled() }}
  with:
    name: test-results
    path: test-results.xml
    if-no-files-found: warn

- name: Report test results
  uses: dorny/test-reporter@<sha>  # e.g. 3eeb9fc888e82e8be2fb356bbeec2750231672bc for v1
  if: ${{ !cancelled() }}
  with:
    name: Tests
    path: test-results.xml
    reporter: java-junit
    fail-on-error: false
```

The `fail-on-error: false` on the reporter step keeps the reporter from masking the actual test step failure. See the project's own [`.github/workflows/ci.yml`](.github/workflows/ci.yml) for a complete working example with pinned SHAs.

### GitLab CI

Use a Nim image; Nim is not available in the default `ruby` image:

```yaml
test:
  image: nimlang/nim:2.0.0
  script:
    - nim c -r -d:bddyJunit=test-results.xml tests/mytest.nim
  artifacts:
    when: always
    reports:
      junit: test-results.xml
```

GitLab parses the JUnit report and surfaces per-test pass/fail in the MR UI.

### CircleCI

Specify a Nim executor; the default Docker images do not include Nim:

```yaml
jobs:
  test:
    docker:
      - image: nimlang/nim:2.0.0
    steps:
      - checkout
      - run:
          name: Run tests
          command: nim c -r -d:bddyJunit=test-results.xml tests/mytest.nim
      - store_test_results:
          path: test-results.xml
```

`store_test_results` picks up JUnit-format XML and adds test insights to the CircleCI dashboard.

---

## Full example

See the [`examples/`](examples/) directory for runnable examples:

| File | Demonstrates |
|---|---|
| [`basic.nim`](examples/basic.nim) | `spec`/`it`/`given`/`act`/`then`, `thrown`/`notThrown`, `cleanup`, `xit` |
| [`data_driven.nim`](examples/data_driven.nim) | `where` pipe tables with name interpolation |
| [`lifecycle.nim`](examples/lifecycle.nim) | `beforeAll`/`afterAll`/`beforeEach`/`afterEach`, nested specs |
| [`pure_functions.nim`](examples/pure_functions.nim) | `verify`/`assert` shorthand |

---

## License

MIT — see [LICENSE](LICENSE).
