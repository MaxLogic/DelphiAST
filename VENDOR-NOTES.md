# Local vendor changes

Base: upstream DelphiAST `38402535ad6018b981f08920836aac99b554cb86` (Support is not and not in).

Adopted open upstream pull requests (DS-832), one commit each, PR author kept:

- #337 (Uwe Raabe), fix multiline string parsing (#336): the scanner increment
  moves into the `else` branch, so the first character of each line inside a
  multiline string is no longer skipped. Closing quotes at column 1 now parse,
  and with LF line endings empty lines or quote runs inside a multiline string
  no longer shift later line numbers. This replaces the earlier local DS-812
  guard: the newline and quote branches already advance, so the scanner can no
  longer step past the terminal NUL. The DS-812 regression test (stable EOF
  coordinates over 100 parses) passes without the guard and fails on upstream
  3840253.
- #346 (Stefan Glienke), various syntax elements: calling conventions and other
  directives on anonymous methods and `reference to` types, `[unsafe]`
  attributes, `varargs`, `end align(<int|identifier>)`, parenthesized `$IF`
  expressions, the `MANAGED_RECORD` define, and the `TCharacter` deprecation
  warnings. `external` and `varargs` directive nodes now carry a `type`
  attribute.
- #350 (Jason Goble), decimal operands in `$IF CompilerVersion/RTLVersion`
  expressions; merged onto #346 (`LValue: Extended` beside its bracket counter).

Known limitation: the lexer's `$IF` evaluator still reads `and`/`or` strictly
left to right and does not handle `NOT (` or `DEFINED (` with a space. With
parentheses support this changes one RTL result for the worse: FireDAC.inc's
SQLite condition (`... or DEFINED(IOS) and (...) or ...`) is now False on Win64.
Only callers that let DelphiAST evaluate conditionals are affected.

Not adopted: #340, #341, #342, #343 (covered by #346 and conflicting with it),
#349 (its warning fix is covered by #346 and does not compile combined with it),
#348 (changes the procedural type tree shape DelphiSemantics reads; needs a
consumer change first).
