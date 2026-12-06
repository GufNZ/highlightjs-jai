# Jai 0.3.x Highlighting Upgrade Plan

**Scope.** Upgrade the Highlight.js definition from `0.2.x` to beta `0.3.001`, the Macro Revamp Beta.
The source is lines 1-335 of `d:/jai/CHANGELOG.txt`; stop at the `0.2.032` heading.
This is a matching plan, not a compiler migration or an implementation.
Preserve `0.2.x` highlighting where the old and new forms can coexist.

## Scope Type and Directives

- [x] Recognise `Scope` as a compiler-provided type.
	- [x] Register `Scope` with the compiler-provided types in [src/languages/jai.js](src/languages/jai.js).
	- [x] Verify parameter, return and local declaration positions, plus `null` assignment, scope comparisons, `#if` and member access in a nested macro.
	Reuse the existing literal, operator and field scopes.
	- [x] Compile a nested macro example with the `0.3.001` Windows compiler and verify that the outer and inner scopes resolve to distinct values.
- [x] Extend the [`DIRECTIVE`](src/languages/jai.js#L27201) name matcher for bare `#scope_current` and `#scope_caller`; parenthesised `#scope_ident`, `#scope_arguments`, `#scope_returns`, `#scope_constants`, `#scope_body`, `#scope_parent` and `#scope_make`; and `#scope_bind`.
Test `#scope_caller` in an inferred macro default and `#scope_parent()` with empty parentheses as well as `#scope_parent(body)`.
Keep the hash and name scopes consistent with existing directives.
Keep `#scope_export`, `#scope_file` and `#scope_module` unchanged, and do not match longer identifiers that share a directive prefix.
- [x] Test `#scope_bind(scope)(x, y, array)` as two consecutive balanced argument lists, with the second list's names highlighted as references rather than declarations.
The generic directive and expression modes already handle this correctly, including nested `#scope_make(#scope_parent(body))` and a trailing declaration.
- [x] Confirm the canonical spellings with the `0.3.001` Windows compiler: `#scope_constants(read_scope)`, `#scope_make(parent)` and `#scope_parent()` compiled, as did `#scope_bind(child)(value)`.
Do not add `#constants_scope`, `#make_scope` or bare `#scope_parent` on the strength of inconsistent changelog snippets.

## Macro Statements and Compatibility

- [x] Verify `#insert,scope(user) body` through the dedicated [`INSERT_DIRECTIVE`](src/languages/jai.js) mode, not just the generic fallback.
Check the comma, modifier, balanced scope expression and subsequent operand independently.
Cover repeated insertions into one scope and `#insert,scope(body_scope) (remove={...}) body` so the scope argument, bindings and operand remain distinct.
Reuse directive modifier and expression scopes.
Regress legacy `#insert body`, `#insert (remove={...}) body`, and `#insert` with strings, `#run` and lambdas.
Repeated scoped inserts and the scoped `remove` binding in a custom `for` expansion also compiled with `jai` `0.3.001`.
- [x] Add context-specific matching for `defer,scope(expr)`, `push_context,defer_pop(expr)` and `return,invoker` around the existing flow-control and context keywords.
Preserve keyword scopes and use existing comma, modifier and parenthesis scopes.
Cover scoped `defer` before a call or block, a semicolon-terminated scoped `push_context` and `return,invoker` with and without return values.
The supported statement forms compiled with Jai `0.3.001`.
Regress bare `defer`, `return`, `push_context` and argument-less `defer_pop`.
Ensure `scope` and `invoker` elsewhere remain ordinary identifiers and that a modifier mode does not consume a following statement.
- [x] Add a realistic five-parameter `for_expansion` fixture with `iterators: Scope`, `body_scope: Scope`, `#scope_bind(iterators)(it, it_index)` and scoped insertion with a `remove` binding.
Verify its declaration, parameter scopes, nested loop header and ordinary or explicitly named `for` expansion call.
Reuse normal procedure and `for` modes; the calling convention and loop-variable renaming do not need dedicated matching.
- [x] Retain existing backtick scopes for identifier reads and declaration identifiers, including legacy iterator declarations.
Also retain highlighting for warned forms `` `defer ``, `` `push_context,defer_pop `` and `` `return ``.
The paired markup regression passed without matcher changes.
Jai `0.3.001` accepted the legacy statement forms with the expected deprecation warnings.
Beta `0.3.001` has not removed them; do not encode future warnings or simulate mixed old/new expansion behaviour.

## Dotless Struct Comparisons

- [x] Add paired scope assertions for compiler-accepted `left == { ... }` in an expression and `if left == { case ... }` as a switch statement.
The aggregate regression in [test/index.js](test/index.js#L580) passed without matcher changes, and the forms compiled and ran with Jai `0.3.001`.
Include a parenthesised comparison in an `if` condition where accepted, a dotted literal control, nested literal braces, and a following declaration.
Verify that `==` remains a comparison operator, the expression braces contain literal values, and the statement's braces and `case` remain in statement context.
Do not globally treat `== {` as a literal opener.

## SDK Data and Verification

- [x] Verify postfix `value.*` and prefix `(.*)value` highlight as dereference operators, while legacy `<<value` keeps its existing scope.
Keep `for value: values.*` in expression context so the type matcher no longer claims its iterable.
The coverage fixture uses the unparenthesised form.
Jai `0.3.001` compiled and ran a probe for both current spellings, legacy `<<value` and a binary shift, with the expected warning for legacy dereference.
- [x] Regenerate standard-library names with the `0.3.001` SDK using `npm run generateStdLib` and `npm run patchStdLib -- -y`.
The generated compiler list now has `Code_Directive_Get_Scope`, `Code_Directive_Set_Scope` and `Code_Directive_Bind_Scope` instead of `Code_Directive_Scope`.
The `DIRECTIVE_SET_SCOPE` enum member is not a standalone generated keyword, and `STATEMENT_IS_DEFERRED` is absent.
The `add_build_string` overload change does not change its spelling or token scope.
- [x] Confirm the remaining changelog changes require no matcher edit.
	- Scope resolution, parenting, binding restrictions and truthiness are compiler semantics.
	The new `Scope` type and directive spellings are covered above.
	- Scoped `defer` execution, old/new `for_expansion` interoperation and iterator renaming affect expansion or execution, not tokenisation.
	Both generations of syntax remain covered.
	- `Input` making `input_handler.window_proc` a constant and `Unicode` fixing iterator renaming in `utf8_iter` do not change source spellings.
	Neither does the `add_build_string` overload change.
	- The array-literal crash, `ifx` overload-set diagnostic, binary `~` diagnostic and Windows `#asm` flag preservation do not require syntax changes.
	The dotless comparison parsing change is covered separately above.
- [x] Verify the matching changes with Jai `0.3.001` compiler examples and focused tests in [test/index.js](test/index.js) that assert exact scopes and statement boundaries with `ignoreIllegals: false`.
The compiler-backed [coverage fixture](test/grammarCoverage/grammar-coverage.jai) includes scoped statements, a dotless comparison, and both legacy and scoped `for_expansion` examples.
Regenerated and reviewed the markup with `npm run generateGrammarCoverageMarkup`; all 12 focused upgrade and coverage tests passed.
- [x] Run release verification against Jai `0.3.001`.
`npm run end2endTest` passed all 53 tests, including explicit highlighting and autodetection, and `npm run typecheck` passed.
The generated scope list and CSS audit report match the tracked baseline, so no theme or reference changes were needed.
The `profileLoop` runner completed 50 warm highlights of the coverage fixture in about 1.6 seconds.
- [x] Bump the `highlightjs-jai` package from `1.2.0` to `1.3.0` in [package.json](package.json) and [package-lock.json](package-lock.json) once the upgrade checks pass.
- [x] Tag the verified release commit with the package version: `git tag 1.3.0`.
