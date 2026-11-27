Mod :: struct {
	vars: [..]string;
	types: [..]string;
	procs: [..]string;
	const: [..]ConstDecl;
	special: [..]string;
	namespaces: [..]string;
	privateProcs: [..]string;	// Procs declared in #scope_module / #scope_file. Not emitted, only used by the constants post-pass to resolve aliases like `visit_files :: posix_visit_files;`.
}

ConstDecl :: struct {
	name:  string;
	value: string;	// First identifier of the RHS.  Used by the post-pass to reclassify aliases as procs.
}

addConst :: (mod: *Mod, name: string, value: string) {
	for mod.const  if it.name == name  return;
	array_add(*mod.const, .{name = name, value = value});
}

JAI_VERSION :: #run compiler_get_version_info(null);

MODULES_TO_EXCLUDE :: string.[
	"AST_Utils",
	"Bucket_Allocator",
	"Jai_Parser",
	"Units"
];

main :: () {
	result, raw_path, err := run_command("where.exe", "jai.exe", capture_and_return_output=true);
	path_overwrite_separators(raw_path, #char "/");
	raw_path = trim(raw_path);
	path := split(raw_path, "/");

	pop(*path);	// jai.exe or jai
	pop(*path);	// bin

	set_working_directory(join(..path, "/"));

	if !is_directory("modules") {
		print("Error: 'modules' directory not found in current working directory!\n");
		exit(1);
	}


	table: Table(string, Mod);

	print("\t/* Begin generated content [Version: %]: */\n", JAI_VERSION);
	print("\tconst STDLIB = {\n");

	files: [..]string;
	visit_files(
		"modules",
		false,
		*files,
		(info, list) => {
			array_add(
				list,
				ifx info.is_directory
					sprint("%/module.jai", info.full_name)
				else
					copy_string(info.full_name));
		},
		visit_directories = true
	);

	//NOTE: this will exclude things where the #import has a subpath, like Android/GLES, on purpose, to cut down on noise.
	//TEST: make sure things like Basic/whatever still get included!
	for path: files {
		name := advance(path, 8);
		name.count = find_index_of_any_from_left(name, "./");
		//if name == "Toolchains"	 continue;	// Not a real module.  -- these moved.
		if ends_with(path, "/module.jai") && !file_exists(path) {
			print("  !Skipping missing file '%' - not a real module.\n", path, to_standard_error=true);
			continue;
		}


		print("[%] In module '%':\n", it_index, name, to_standard_error=true);
		mod := find_or_add(*table, name);
		subMod: Mod;
		if parseModule(path, name, *subMod) {
			for subMod.procs {
				array_add_if_unique(*mod.procs, it);
			}
			for subMod.types {
				array_add_if_unique(*mod.types, it);
			}
			for subMod.vars {
				array_add_if_unique(*mod.vars, it);
			}
			for subMod.const {
				addConst(mod, it.name, it.value);
			}
			for subMod.special {
				mergeSpecials(mod, it);
			}
			for subMod.privateProcs {
				array_add_if_unique(*mod.privateProcs, it);
			}
		} else {
			print("  !Skipping file '%'\n", path, to_standard_error=true);
		}
	}

	keys: [..] string;
	for table {
		array_add(*keys, it_index);
	}
	quick_sort(keys, compare_strings);

	// Final post-pass (runs after every module has been parsed and merged): reclassify constants whose value refers to a known proc.
	// For each module, we consider that module's own private procs (from #scope_module/#scope_file)
	//  plus all public procs from every module, since aliases like Atomics'
	//  `atomic_swap :: atomic_exchange;` reference procs from other modules (Preload, in that case).
	// Private procs from OTHER modules are intentionally excluded: they're not visible across module boundaries, so an alias can't be resolving to one of them.
	allPublicProcs: Table(string, bool);
	for mod: table {
		for mod.procs {
			table_set(*allPublicProcs, it, true);
		}
	}

	for * mod: table {
		i := 0;
		while i < mod.const.count {
			c := mod.const[i];
			if !c.value {
				i += 1;
				continue;
			}


			isProc := table_find(*allPublicProcs, c.value);
			if !isProc {
				for mod.privateProcs {
					if it == c.value {
						isProc = true;
						break;
					}
				}
			}

			if isProc {
				array_add_if_unique(*mod.procs, c.name);
				array_unordered_remove_by_index(*mod.const, i);
			} else {
				i += 1;
			}
		}
	}

	for keys {
		name := it;
		_, mod := table_find(*table, name);
		if mod.procs.count {
			print("\t\t'built_in.stdLib.%': [\n", name);
			for mod.procs {
				print("\t\t\t'%',\n", it);
			}
			print("\t\t],\n");
		}
		if mod.types.count {
			print("\t\t'type.stdLib.%': [\n", name);
			for mod.types {
				print("\t\t\t'%',\n", it);
			}
			print("\t\t],\n");
		}
		if mod.vars.count {
			print("\t\t'variable.stdLib.%': [\n", name);
			for mod.vars {
				print("\t\t\t'%',\n", it);
			}
			print("\t\t],\n");
		}
		if mod.const.count {
			print("\t\t'variable.stdLib.%.constant': [\n", name);
			for mod.const {
				print("\t\t\t'%',\n", it.name);
			}
			print("\t\t],\n");
		}
		if mod.special.count {
			for mod.special {
				found, kind, names := split_from_left(it, #char "|");
				print("\t\t'%': [\n", kind);
				list := split(names, ",");
				for list {
					print("\t\t\t'%',\n", it);
				}
				print("\t\t],\n");
			}
		}
	}

	print("\t};\n\t/* :End generated content. */\n");
}

PRIMITIVES :: string.[
	"bool",
	"u8", "u16", "u32", "u64", "U128",
	"s8", "s16", "s32", "s64", "S128",
	"float", "float64",
	"string",
	"Any",
	"Type", "Type_Info",
	"void",
	"#Context"
];

isPrimative :: (line: string) -> bool {
	for PRIMITIVES {
		if starts_with(line, it) && line[it.count] == #char ";" {
			return true;
		}
	}

	return false;
}

isProcValue :: (value: string) -> bool {
	if !value || value[0] != #char "(" {
		return false;
	}


	depth := 1;
	hasContent := false;
	hasTopLevelColon := false;
	inString := false;
	escaped := false;
	index := 1;
	while index < value.count {
		char := value[index];
		if inString {
			if escaped {
				escaped = false;
			} else if char == #char "\\" {
				escaped = true;
			} else if char == #char "\"" {
				inString = false;
			}
		} else if char == #char "\"" {
			inString = true;
			if depth == 1 {
				hasContent = true;
			}
		} else if char == #char "(" {
			depth += 1;
			if depth == 2 {
				hasContent = true;
			}
		} else if char == #char ")" {
			depth -= 1;
			if depth == 0 {
				rest := advance(value, index + 1);
				rest = eat_spaces(rest);
				return !hasContent || hasTopLevelColon || starts_with(rest, "->") || starts_with(rest, "{") || starts_with(rest, "#");
			}
		} else if depth == 1 && !is_space(char) {
			hasContent = true;
			if char == #char ":" {
				hasTopLevelColon = true;
			}
		}


		index += 1;
	}


	// A declaration may continue on following lines; retain the old behavior when its first line only opened the parameter list.
	return !hasContent || hasTopLevelColon;
}

mergeSpecials :: (mod: *Mod, entry: string) {
	_, kind, namesStr := split_from_left(entry, #char "|");
	for mod.special {
		found, k, n := split_from_left(it, #char "|");
		if found && k == kind {
			names := split(n, ",");
			newNames := split(namesStr, ",");
			namesList: [..]string;
			for names {
				array_add(*namesList, it);
			}
			for newNames {
				array_add_if_unique(*namesList, it);
			}
			mod.special[it_index] = sprint("%|%", kind, join(..namesList, ","));
			return;
		}
	}

	array_add(*mod.special, entry);
}

appendSpecial :: (mod: *Mod, kind: string, name: string) {
	for mod.special {
		found, k, names := split_from_left(it, #char "|");
		if found && k == kind {
			mod.special[it_index] = sprint("%,%", mod.special[it_index], name);
			return;
		}
	}


	array_add(*mod.special, sprint("%|%", kind, name));
}

ModuleParams :: enum {
	NONE;
	MODULE;
	PROGRAM;
};

parseModule :: (path: string, name: string, mod: *Mod) -> bool {
	for MODULES_TO_EXCLUDE {
		if name == it {
			print(" ! Skipping excluded module %.\n", name, to_standard_error=true);
			return false;
		}
	}


	print("  Parsing file '%'\n", path, to_standard_error=true);
	content, success := read_entire_file(path);
	if contains(path, "ps5") || ends_with(path, "switch.jai") || ends_with(path, "switch2.jai") || contains(path, "intendo") || ends_with(path, "ounce.jai") {
		print("    404 file '%'\n", path, to_standard_error=true);
		return false;
	} else {
		assert(success, "Unable to read file '%'", path);
	}


	lines := split(content, "\n");
	commentDepth := 0;
	terminator: string;
	public := true;
	inContext := false;
	staticIfDepth := 0;
	staticIfCaseDepth := 0;
	publicBeforeStaticIf: [..]bool;
	delimiters :: "/:#";
	skipCount := 0;
	usingActive := false;
	usingScope := false;
	for it, lineNum: lines {
		if skipCount > 0 {
			skipCount -= 1;
			continue;
		}


		line := it;	// Need a mutable copy.
		if line.count == 0  continue;


		if line[line.count - 1] == #char "\r"  line.count -= 1;
		if line.count == 0  continue;


		if commentDepth == -1 {
			test := eat_spaces(line);
			i := find_index_from_left(test, ";");
			if test == terminator || i == terminator.count && starts_with(test, terminator) {
				print("  _done Skipping `#string %` at '%:%'\n", terminator, path, lineNum + 1, to_standard_error=true);
				commentDepth = 0;
				terminator.count = 0;
			}

			continue;
		}


		nextLine := false;
		if staticIfDepth {
			index := 0;
			while index < (staticIfDepth + staticIfCaseDepth) << 2 {
				if starts_with(line, "#if") {
					if !ends_with(line, ";") {
						array_add(*publicBeforeStaticIf, public);	// push.
						staticIfDepth += 1;
					}

					advance(*line);
				} else if line[0] == #char "\t" {
					advance(*line);
					index += 4;
				} else if line[0] == #char " " && line.count > 3 && line[1] == #char " " && line[2] == #char " " && line[3] == #char " " {
					advance(*line, 4);
					index += 4;
				} else if line[0] == #char "}" {
					advance(*line);
					line = eat_spaces(line);
					if starts_with(line, "else") {
						public = pop(*publicBeforeStaticIf);
						array_add(*publicBeforeStaticIf, public);	// push.
						nextLine = true;
						break;
					};


					if staticIfCaseDepth == staticIfDepth {
						staticIfCaseDepth -= 1;
					}
					staticIfDepth -= 1;
					public = pop(*publicBeforeStaticIf);
					break;
				} else if staticIfCaseDepth && starts_with(line, "case") {
					advance(*line, find_index_from_left(line, ";") + 1);
					line = eat_spaces(line);
					break;
				} else {
					nextLine = true;
					break;
				}
			}
		}

		if nextLine  continue;


		index := find_index_of_any_from_left(line, delimiters);
		if inContext {
			if line == "}" {
				inContext = false;
			} else {
				line = eat_spaces(line);
				if starts_with(line, "//") {
					// Just a comment, ignore.
				} else {
					found, proc := split_from_left_by_any(line, " \t:");
					if found && proc {
						if proc == "default_allocator" {
							appendSpecial(mod, "variable.context.constant", proc);
						} else {
							appendSpecial(mod, "variable.context", proc);
						}
					}
				}
			}

			continue;
		}


		while index > -1 {
			defer index = find_index_of_any_from_left(line, delimiters);;

			if line[index] == #char "#" {
				if starts_with(line, "#if") {
					if !ends_with(line, ";") {
						array_add(*publicBeforeStaticIf, public);
						staticIfDepth += 1;
					}
					if ends_with(line, "== {") {
						staticIfCaseDepth += 1;
					}

					advance(*line);
					continue;
				} else if starts_with(line, "#scope_file") || starts_with(line, "#scope_module") {
					public = false;
					break;
				} else if starts_with(line, "#scope_export") {
					public = true;
					break;
				} else if starts_with(line, "#load") {
					file := advance(line, 7);
					file.count = find_index_from_left(file, #char "\"");
					file = join(path_strip_filename(path), file);
					print("    Loading file '%' : %\n", file, public, to_standard_error=true);
					if public {
						subMod: Mod;
						if parseModule(file, name, *subMod) {
							for subMod.procs {
								array_add_if_unique(*mod.procs, it);
							}
							for subMod.types {
								array_add_if_unique(*mod.types, it);
							}
							for subMod.vars {
								array_add_if_unique(*mod.vars, it);
							}
							for subMod.const {
								addConst(mod, it.name, it.value);
							}
							for subMod.special {
								mergeSpecials(mod, it);
							}
							for subMod.privateProcs {
								array_add_if_unique(*mod.privateProcs, it);
							}
						} else {
							print("  !Skipping file '%'\n", file, to_standard_error=true);
						}
					}
					break;
				} else if starts_with(line, "#add_context") {
					advance(*line, 12);
					line = eat_spaces(line);
					found, proc := split_from_left_by_any(line, " \t:");
					if found && proc {
						appendSpecial(mod, sprint("variable.stdLib.%.context", name), proc);
					}
					break;
				} else if starts_with(line, "#module_parameters") {
					skipCount = processModuleParams(lineNum, content, name, mod);
					break;
				} else {
					break;	//QUESTION: is it safe toignore other preprocessor directives?
				}
			}


			if line[index] == #char "/" {
				if index + 1 < line.count {
					if line[index + 1] == #char "/" && !commentDepth {
						// line comment; next line:
						break;
					} else if line[index + 1] == #char "*" {
						// block comment start:
						commentDepth += 1;
						advance(*line, index + 2);
						continue;
					} else if index && line[index - 1] == #char "*" {
						// block comment end:
						commentDepth -= 1;
						assert(commentDepth >= 0, "Unmatched block comment end in %", line);
						advance(*line, index + 1);
						if commentDepth  continue;


						index = find_index_of_any_from_left(line, "/:");
						if index == -1 {
							break;
						}
					} else {
						advance(*line, index + 1);
						continue;
					}
				} else if index && line[index - 1] == #char "*" {
					// block comment end:
					commentDepth -= 1;
					assert(commentDepth >= 0, "Unmatched block comment end in %", line);
					advance(*line, index + 1);
					if commentDepth  continue;


					index = find_index_of_any_from_left(line, delimiters);
					if index == -1 {
						break;
					}
				} else {
					advance(*line, index + 1);
					continue;
				}
			}


			if line[index] == ":" {
				if commentDepth {
					// inside a block comment, ignore.
					advance(*line, index + 1);
					continue;
				}


				if usingActive || !(starts_with(line, " ") || starts_with(line, "\t")) {
					if usingActive {
						while is_space(line[0]) {
							advance(*line);
							index -= 1;
						}
					}
					if index + 1 < line.count && line[index + 1] == ":" {
						found, proc := split_from_left_by_any(line, " \t:");
						if found && proc {
							if proc == "using" {
								usingScope = ends_with(line, "{");
								advance(*line, 6);
								index -= 6;
								found, proc = split_from_left_by_any(line, " \t:");
								usingActive = true;
								assert(found);
							}
							if starts_with(proc, "operator") && !starts_with(proc, "operator_") {
								print("    -Skipping %\n", line, to_standard_error=true);
								break;
							}

							advance(*line, index + 2);
							line = eat_spaces(line);
							isProc := isProcValue(line) || starts_with(line, "inline") || starts_with(line, "no_inline");
							if isProc {
								if public && proc == "get_plugin" && name != "Program_Print" {
									print("    <Skipping plugin %\n", name, to_standard_error=true);
									return false;
								}

								if !(proc == "main" || proc == "for_expansion") {
									if public {
										array_add_if_unique(*mod.procs, proc);
									} else {
										// Track private procs so the const post-pass can resolve aliases like `visit_files :: posix_visit_files;`.
										array_add_if_unique(*mod.privateProcs, proc);
									}
								}
							} else if !public {
								// For non-proc private decls we still want to bail out; we only track private procs for alias resolution.
								break;
							} else if starts_with(line, "struct") || starts_with(line, "enum") || isPrimative(line) || starts_with(line, "#type") {
								array_add_if_unique(*mod.types, proc);

								if proc == "Context_Base" {
									inContext = true;
								}
							} else if starts_with(line, "#import") {
								print("    ?found namespace: % :: %\n", proc, line, to_standard_error=true);
								array_add_if_unique(*mod.namespaces, proc);
							} else {
								namespace := line;
								namespace.count = find_index_from_left(namespace, #char ".");
								if array_find(mod.namespaces, namespace) {
									print("    #Skipping assign from namespaced import % :: %\n", proc, line, to_standard_error=true);
									break;
								}


								// Skip #foreign / #library declarations (optionally preceded by a "..." string literal).
								rest := line;
								if rest.count && rest[0] == #char "\"" {
									advance(*rest);
									endQuote := find_index_from_left(rest, #char "\"");	// Assumes name mangling will never include a '"'.
									if endQuote > -1 {
										advance(*rest, endQuote + 1);
										rest = eat_spaces(rest);
									}
								}
								if starts_with(rest, "#foreign") || starts_with(rest, "#library") {
									print("    -Skipping foreign/library % :: %\n", proc, line, to_standard_error=true);
									break;
								}


								alias := line;
								while is_alnum(alias[0])  alias.data += 1;
								alias.count = alias.data - line.data;
								alias.data = line.data;
								if array_find(mod.procs, alias) {
									array_add_if_unique(*mod.procs, proc);
								} else {
									// Store both the constant's name and the first identifier of its value so the
									// post-pass in main() can reclassify it as a proc if the value later resolves.
									addConst(mod, proc, alias);
								}

								i := find_index_from_left(line, "#string");
								if i > -1 {
									advance(*line, i + 7);
									line = eat_spaces(line);
									commentDepth = -1;
									terminator = copy_string(line);
									print("  ~Skipping `#string %` from '%:%'\n", terminator, path, lineNum + 1, to_standard_error=true);
									break;
								}
							}


							break;
						}
					} else if find_index_from_left(line, #char "=") > -1 {
						if !public  break;


						found, var := split_from_left_by_any(line, " \t:");
						if found && var {
							array_add_if_unique(*mod.vars, var);
							break;
						} else {
							advance(*line, index + 2);
						}
					} else if find_index_from_left(line, #char ":") > -1 {
						if !public  break;


						found, var := split_from_left_by_any(line, " \t:");
						if found && var {
							array_add_if_unique(*mod.vars, var);
							break;
						} else {
							advance(*line, index + 2);
						}
					}
				} else {
					break;
				}
			}
		}

		if line && (contains(line, "}") || !usingScope && ends_with(line, ";"))  usingActive = false;
	}

	return true;
}

processModuleParams :: (lineNum: int, content: string, name: string, mod: *Mod) -> int {
	auto_release_temp();

	lexer: Lexer;
	while lineNum {
		index := find_index_from_left(content, #char "\n");
		advance(*content, find_index_from_left(content, #char "\n") + 1);
		lineNum -= 1;
	}
	set_input_from_string(*lexer, content);
	while 1 {
		token := peek_next_token(*lexer);
		defer eat_token(*lexer);

		if token.type == #char "#" {
			eat_token(*lexer);
			token = peek_next_token(*lexer);
			if token.type == .IDENT && token.ident_value.name == "module_parameters" {
				break;
			}
		}
	}

	// Expecting a "("
	token := peek_next_token(*lexer);
	assert(token.type == #char "(", "Expected '(' but got '%' after #module_parameters in module '%'", ifx token.type < 256  string.{1, *token.type.(u8)} else tprint("%", token.type), name);
	eat_token(*lexer);
	parseDeclarations(*lexer, name, mod, ModuleParams.MODULE);
	token = peek_next_token(*lexer);
	if token.type == #char "(" {
		eat_token(*lexer);
		parseDeclarations(*lexer, name, mod, ModuleParams.PROGRAM);
	}

	return lexer.current_line_number - 1;
}

parseDeclarations :: (lexer: *Lexer, name: string, mod: *Mod, mode: ModuleParams) {
	token := peek_next_token(lexer);
	if token.type == #char ")" {
		eat_token(lexer);
		return;
	}


	depth := 1;	// We start after the first "("
	while depth {
		defer token = peek_next_token(lexer);

		if token.type == .END_OF_INPUT {
			assert(false, "Unexpected end of input in #module_parameters in module '%'", name);
		}

		if token.type == .IDENT {
			ident := copy_string(token.ident_value.name);
			appendSpecial(mod, tprint("variable.stdLib.%.%", name, ifx mode == .MODULE  "moduleParam" else "programParam"), ident);
			eat_token(lexer);
			token = peek_next_token(lexer);
			assert(token.type == #char ":", "Expected ':' but got '%' after identifier in #module_parameters in module '%'", ifx token.type < 256  string.{1, *token.type.(u8)} else tprint("%", token.type), name);
			while (depth-1) || token.type != #char "," {
				eat_token(lexer);
				token = peek_next_token(lexer);
				if token.type == #char "(" || token.type == #char "{" || token.type == #char "[" || token.type == .BEGIN_ARRAY_LITERAL || token.type == .BEGIN_STRUCT_LITERAL {
					depth += 1;
				} else if token.type == #char ")" || token.type == #char "}" || token.type == #char "]" {
					depth -= 1;
					if !depth {
						break;
					}
				}
			}


			eat_token(lexer);
		} else {
			assert(false, "Unexpected token '%' in #module_parameters in module '%'", ifx token.type < 256  string.{1, *token.type.(u8)} else tprint("%", token.type), name);
		}
	}
}

//#run main();

#import "Basic";
#import "Compiler";
#import "File";
#import "File_Utilities";
#import "Hash_Table";
#import "Jai_Lexer";
#import "Process";
#import "Sort";
#import "String";
