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

## Later local fixes

- `5c4dc92` (DS-830) separates a generic closing `>` from an adjacent
  default `=` in both parameter and argument lists. Comparisons keep `>=`.
- `6ab7334`, `bbb3f88` and `b3aae29` (DS-833) supersede the earlier
  left-to-right conditional evaluator. It handles Boolean precedence,
  grouping, spaced operators, decisive operands with unknown declarations
  and malformed numeric versions. It cannot resolve arbitrary symbols.

## Parser and regression updates

These are local adaptations. The original PRs have broader or different diffs.

- Allow an omitted semicolon after `forward` and keep the semicolon callback
  when present. Reject adjacent exported routines missing their separator.
  Based on JBontes' [8ad0174](https://github.com/RomanYankovsky/DelphiAST/commit/8ad0174612a6fc2ca76acbf2fa1f33b5cc46865f)
  in [#231](https://github.com/RomanYankovsky/DelphiAST/pull/231).
- Recognize contextual `WinAPI` in calling conventions, including anonymous
  methods and reference types. Append the token to keep existing ordinals.
  Adapted from Irame's [#316](https://github.com/RomanYankovsky/DelphiAST/pull/316)
  (`01d7335`) to the #346 grammar.
- Parse literal helper statements and distinguish member access, ranges,
  trailing decimal points and signed exponents. Based on Wosi's
  [#268](https://github.com/RomanYankovsky/DelphiAST/pull/268) (`cfc38b0`)
  and the scanner in Alexey Temushkin's [8104ac6](https://github.com/alexeydott/DelphiAST/commit/8104ac65540edef58e5aaf6799388ae82f31bc3c).
- Set `anClass` on each field of a `class var` section. Scope storage to the
  declaring owner so nested fields and following sections stay independent.
  Related work by Wosi in [#215](https://github.com/RomanYankovsky/DelphiAST/pull/215)
  (`7f21dbf`) and David Novo in [1da8dac](https://github.com/De-Novo-Research/DelphiAST/commit/1da8dac).
- Parse record alignment expressions, including a leading parenthesized
  group. Keep simple round nodes. `anAlign` contains the complete token
  text with normalized spacing, so `(N)` replaces the old lone `(`.
  #346 only covered simple values. See Uwe Raabe's
  [#341](https://github.com/RomanYankovsky/DelphiAST/pull/341) (`6d82270`).
- Rename the internal stream helper to avoid recursively calling the
  Free Pascal 3.2.2 `DataString` getter. Add the [headless regression
  runner](Test/README.md) for Delphi and FPC, including snippet discovery,
  structural checks, lexical boundaries and negative cases.

Remaining exclusions from the original review include #340, #342 and #343
(overlap with #346), #349 (incompatible with #346) and #348 (changes the
procedural type tree shape read by DelphiSemantics).

### Field and alignment follow-up

Keep class storage across attributes and contextual names such as `Name`,
`Index` and `Default`. Retain attribute nodes in declaration order and end
the section before an instance method or new visibility section. Keep a
simple alignment value as a leaf before a hint such as `deprecated`.
The headless suite checks these boundaries.

### Include expansion

Bound active include depth to 64 files in addition to the root. Reject the
next expansion before opening it, including with define processing off.
Guarded re-entry and sequential includes remain valid. Parse quoted names
and both directive delimiters within the current token. Respect inactive
branches for parenthesized includes. With an include handler installed,
malformed filenames and excessive depth raise `EIncludeDirectiveError`
(a subclass of `EIncludeError`) in the lexer. The tree builder reports
`ESyntaxTreeException` with the directive's position. Release stacked
buffers and parser-owned streams on parse failure.

Adapted from Alexey Temushkin's [95425f5](https://github.com/alexeydott/DelphiAST/commit/95425f512cd103fd96a814ff5f89a2fa92868f3e)
and [f420100](https://github.com/alexeydott/DelphiAST/commit/f420100b833eb4b87d8db172c1f0bb2220f0ad1f).
The regression runner checks the boundary, handler calls and diagnostics.

### Incomplete expressions

Report a missing operand before popping a unary or binary operator's inputs.
Release detached expression clones on failure, including partially assembled
subtrees. Regression cases cover incomplete member access, a missing right
operand after multiplication and a missing unary operand.

Operand checks adapted from Alexey Temushkin's [db0b823](https://github.com/alexeydott/DelphiAST/commit/db0b823d6be5a8b4c196ca4ebb53c56b8fcaeba4).
