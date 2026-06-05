## bddy data-driven tests: where: pipe tables with name interpolation
import bddy

proc fizzbuzz(n: int): string =
  if n mod 15 == 0: "FizzBuzz"
  elif n mod 3 == 0: "Fizz"
  elif n mod 5 == 0: "Buzz"
  else: $n

proc clamp(x, lo, hi: int): int = max(lo, min(hi, x))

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
      30 | "FizzBuzz"

spec "clamp":
  it "clamp(#x, #lo, #hi) == #expected":
    given:
      var c: int
    act:
      c = clamp(x, lo, hi)
    then:
      c == expected
    where:
      x  | lo | hi | expected
      5  | 0  | 10 | 5
      -1 | 0  | 10 | 0
      11 | 0  | 10 | 10
      3  | 3  | 3  | 3

spec "arithmetic":
  it "#a + #b == #sum":
    verify:
      a + b == sum
    where:
      a  | b  | sum
      1  | 2  | 3
      0  | 0  | 0
      -5 | 5  | 0
