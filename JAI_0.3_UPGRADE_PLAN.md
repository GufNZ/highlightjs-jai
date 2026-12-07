# Jai 0.3.002 Highlighting Upgrade Plan

Upgrade the `highlightjs-jai` `1.3.0` grammar from Jai beta `0.3.001` to beta `0.3.002` (Macro Revamp Part 2, 6 December 2026).
The completed `0.3.001` plan is preserved in tag `1.3.0`.
The source is `d:/jai/CHANGELOG.txt`: lines 1-62 cover the new release, and lines 63-395 contain the revised `0.3.001` entry.
The native Windows `jai` on `PATH` reports beta `0.3.002`.

## Changelog Corrections

- [x] Verify the revised `0.3.001` examples against the compiler and existing fixtures.
Both focused scope highlighting tests passed without grammar changes.
	- [x] Confirmed `#scope_constants(...)` and `#scope_make(...)` with Jai `0.3.002`.
	`#scope_constants(Int_Box)` resolved the baked `Element` type; passing a mutable instance, as in the revised example, was rejected because the argument must be constant.
	Do not add aliases for the earlier `#constants_scope` and `#make_scope` typos.
	- [x] Confirmed `#scope_make(#scope_parent())` compiles.
	The example with bare `#scope_parent` was rejected with `'(' expected`.
	- [x] Compiled and ran a complete export example: create `scope` with `#scope_make`, bind with `#scope_bind(scope)(x)`, then return it with `return,macro_constant`.
	The `using Export();` caller verified `x == 7`.
	The separate `#scope_bind(scope, x)` probe was rejected with `')' expected` even with a declared destination.

## Macro Returns and Scope Imports

- [x] Support `return,macro_constant` in the return-statement context.
	- [x] Added exact scope assertions in [test/index.js](test/index.js) for the keyword, comma, modifier, scalar and `Scope` operands, and next statement, with `ignoreIllegals: false`.
	Standalone `macro_constant` and `macro_constant_extra` do not receive the modifier scope.
	- [x] The regression confirmed the missing scope.
	Extended the existing rule as [`RETURN_MODIFIER`](src/languages/jai.js#L28354), preserving scopes, precedence and word boundaries for `return,invoker`.
	All three focused tests passed, including ordinary and backticked return coverage.
	The compiler still enforces the single-return restriction.
- [x] Verify `using` on a `Scope` without introducing type-aware highlighting.
	- [x] Compiled and ran a Jai `0.3.002` probe.
	A `#assert` confirmed the scalar macro result was constant at the call site.
	Runtime assertions verified the imported name after both `using Export();` and `using captured;`, with ordinary struct `using` as a control.
	- [x] Added exact highlighting assertions in [test/index.js](test/index.js) for the `using` keyword, call or scope reference, semicolon, following declaration and imported-name reference.
	All three forms passed with the existing matcher.
- [x] Retain legacy backtick highlighting.
`0.3.002` deprecates all backtick uses but does not yet warn on general use.
The focused regression in [test/index.js](test/index.js) passed with `ignoreIllegals: false` for reads, ordinary exported declarations, legacy `for_expansion` iterator declarations and the statement forms that already warn.
No matcher change was needed.

## Fixtures and SDK Data

- [x] Extend [test/grammarCoverage/grammar-coverage.jai](test/grammarCoverage/grammar-coverage.jai) with the verified scalar return and scope import examples.
The fixture compiled and ran with Jai `0.3.002`, including a compile-time scalar assertion and runtime assertions for both `using` forms.
Regenerated and reviewed the markup pair; all six focused coverage and macro tests passed.
- [x] Audit the remaining changelog changes for highlighting impact.
	- [x] Jai `0.3.002` compiled and ran assertions for chained scope dereferences, null and non-null scope truthiness, and `defer,scope(target)` firing when its explicit enclosing block closed inside a `for_expansion`.
	An initial counter assertion using `#scope_ident(value)` as the target did not pass; the explicit target probe verified the close timing directly.
	Highlighting the passing probe with `ignoreIllegals: false` confirmed the existing property, condition and defer modifier scopes.
	- [x] The non-constant `Scope` diagnostic, x64 CodeView warning, constant declarations in `Context`, and eight-channel DirectSound fix in `Sound_Player` introduce no source spellings.
	Ran `npm run generateStdLib` and `npm run patchStdLib -- -y`; only the compiler-version header changed, and the embedded dictionary matches the generated file.

## Verification and Release

- [x] Run `npm run end2endTest` with Jai `0.3.002`, then `npm run typecheck`.
All 55 tests passed, including explicit highlighting, autodetection and markup snapshots, and the typecheck passed.
The markup diff contains only the new coverage example; the emitted scope list and CSS audit match the tracked baseline.
Shared expression matching is unchanged, so no profiling was required.
- [x] Run the full distribution build with `npm run build` after verification.
Rollup rebuilt all five release bundles, and the copied stylesheet in `dist/styles/` matches its source byte for byte.
- [x] Once verification and the full build pass, bump `highlightjs-jai` from `1.3.0` to the `1.3.1` point release in [package.json](package.json) and [package-lock.json](package-lock.json).
Leave the upstream `highlight.js` dependency unchanged.
- [x] Tag the committed, verified release `1.3.1`, using the package version rather than the Jai compiler version.
Do not tag the old `1.3.0` commit.
