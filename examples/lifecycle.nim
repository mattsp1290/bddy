## bddy lifecycle hooks: beforeAll/afterAll/beforeEach/afterEach and nested specs
import bddy

# Simulated in-memory cache to demonstrate hook usage
type Cache = object
  store: seq[(string, string)]
  hitCount: int

proc set(c: var Cache, key, val: string) = c.store.add((key, val))
proc get(c: var Cache, key: string): string =
  for (k, v) in c.store:
    if k == key:
      c.hitCount += 1
      return v
  ""
proc clear(c: var Cache) =
  c.store = @[]
  c.hitCount = 0
proc len(c: Cache): int = c.store.len

var cache: Cache

spec "Cache with lifecycle hooks":
  beforeAll:
    # Runs once before the first test — use for expensive one-time setup
    cache = Cache()

  afterAll:
    # Runs once after the last test — symmetric teardown for beforeAll
    cache = Cache()

  beforeEach:
    # Runs before every test — use to reset per-test state
    cache.clear()

  afterEach:
    # Runs after every test — use for per-test cleanup (logging, releasing handles)
    discard cache.len  # no-op here; real code would close a handle or flush a buffer

  it "cache starts empty after beforeEach":
    then:
      cache.len == 0

  it "set and get round-trip":
    act:
      cache.set("name", "alice")
    then:
      cache.get("name") == "alice"

  it "get returns empty string for missing key":
    then:
      cache.get("missing") == ""

  spec "nested: hit counting":
    # Inner beforeEach runs AFTER outer beforeEach; inner afterEach runs BEFORE outer afterEach
    beforeEach:
      cache.set("x", "1")
      cache.set("y", "2")

    it "hit count increments on get":
      act:
        discard cache.get("x")
        discard cache.get("y")
      then:
        cache.hitCount == 2

    it "miss does not increment hit count":
      act:
        discard cache.get("z")
      then:
        cache.hitCount == 0
