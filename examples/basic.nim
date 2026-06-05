## bddy basics: spec, it, given/act/then, thrown/notThrown, xit, cleanup
import bddy

type Stack[T] = object
  items: seq[T]

proc push[T](s: var Stack[T], item: T) = s.items.add(item)
proc pop[T](s: var Stack[T]): T =
  if s.items.len == 0:
    raise newException(IndexDefect, "stack is empty")
  result = s.items.pop()
proc len[T](s: Stack[T]): int = s.items.len
proc isEmpty[T](s: Stack[T]): bool = s.items.len == 0

spec "Stack":
  it "starts empty":
    given:
      let s = Stack[int]()
    then:
      s.isEmpty == true
      s.len == 0

  it "push increases length":
    given:
      var s = Stack[int]()
    act:
      s.push(42)
    then:
      s.len == 1
      s.isEmpty == false

  it "pop returns the last pushed value":
    given:
      var s = Stack[int]()
      s.push(10)
      s.push(20)
      var top: int
    act:
      top = s.pop()
    then:
      top == 20
      s.len == 1

  it "pop on empty stack raises IndexDefect":
    given:
      var s = Stack[int]()
    act:
      discard s.pop()
    then:
      thrown(IndexDefect)

  it "pop does not raise when stack is non-empty":
    given:
      var s = Stack[int]()
      s.push(99)
    act:
      discard s.pop()
    then:
      notThrown(IndexDefect)

  it "cleanup: block runs after then: (like a finally)":
    given:
      var log: seq[string] = @[]
    act:
      log.add("body")
    then:
      log == @["body"]  # cleanup runs after then:, not before
    cleanup:
      log = @[]  # teardown: runs even if then: assertions fail

  xit "PENDING: concurrent push is not yet implemented":
    then:
      # xit skips at runtime, but the body is still type-checked at compile time
      1 == 2
