## bddy verify:/assert: for pure function testing
import bddy, math, strutils, sequtils

proc hypotenuse(a, b: float): float = sqrt(a * a + b * b)

proc isPalindrome(s: string): bool =
  let n = s.len
  for i in 0 ..< n div 2:
    if s[i] != s[n - 1 - i]: return false
  true

proc capitalizeFirst(s: string): string =
  if s.len == 0: return s
  result = s
  result[0] = result[0].toUpperAscii()

spec "hypotenuse":
  it "3-4-5 right triangle":
    verify:
      # float == is safe here: 3-4-5 triple is exactly representable in IEEE 754
      hypotenuse(3.0, 4.0) == 5.0

  it "degenerate: one leg is zero":
    verify:
      hypotenuse(0.0, 5.0) == 5.0
      hypotenuse(5.0, 0.0) == 5.0

spec "isPalindrome":
  it "known palindromes and non-palindromes":
    verify:
      isPalindrome("racecar") == true
      isPalindrome("hello") == false
      isPalindrome("") == true
      isPalindrome("a") == true

  it "isPalindrome(#s) == #expected":
    verify:
      isPalindrome(s) == expected
    where:
      s        | expected
      "level"  | true
      "world"  | false
      "madam"  | true
      "nim"    | false

spec "capitalizeFirst":
  it "assert: is an alias for verify:":
    assert:
      capitalizeFirst("hello") == "Hello"
      capitalizeFirst("nim") == "Nim"
      capitalizeFirst("") == ""

  it "capitalizeFirst with given:":
    given:
      let words = @["spock", "rspec", "bddy"]
    verify:
      words.mapIt(capitalizeFirst(it)) == @["Spock", "Rspec", "Bddy"]
