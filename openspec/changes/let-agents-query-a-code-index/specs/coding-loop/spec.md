## ADDED Requirements

### Requirement: `coding-loop/FR-1874` - a code index answers where code lives

`Lagrange.Loop.CodeIndex.build/2` SHALL keep, in one term file under the
checkout's `_build/`, for each tracked `.ex` and `.exs` file its modules with
lines, its public functions with arity and line, the modules and
`Module.function` calls it names with aliases resolved, and the requirement
ids it cites, and for each contract scenario the `test:` path it names. A
rebuild SHALL parse only files whose size or mtime changed, SHALL drop
deleted files and SHALL rebuild an index file that does not decode.
`mix lagrange.where QUERY` SHALL print `Lagrange.Loop.CodeIndex.where/2`'s
answer for a module, `Module.function[/arity]`, a file path, a requirement
or scenario id or a bare function name, with at most 12 rows per section.

#### Scenario: a module answer {#coding-loop/FR-1874/S1}
- **GIVEN** a module with two public functions and one private, a user file and a test file naming it
- **WHEN** the module is asked
- **THEN** the answer is its file and line, its public functions with arity and line without the private one, its caller file and its test file; a nested module is found at its own line

#### Scenario: a function answer {#coding-loop/FR-1874/S2}
- **GIVEN** the same files
- **WHEN** `Module.function/2`, `Module.function` with a wrong arity, a bare name and an unknown module are asked
- **THEN** the first gives file, line and callers, the second says no public function, the third lists every definition and the last says nothing matches

#### Scenario: a file answer {#coding-loop/FR-1874/S3}
- **GIVEN** a library file, a test file naming its module and a path not in the index
- **WHEN** each is asked
- **THEN** the library file lists its modules and tests, the test file lists the modules it covers and the missing path says it is not indexed

#### Scenario: an id answer {#coding-loop/FR-1874/S4}
- **GIVEN** a contract whose scenario names a test with `app:` and a source file that cites the id
- **WHEN** the id is asked
- **THEN** the answer lists the test under `packages/APP/` and the citing file

#### Scenario: an incremental rebuild {#coding-loop/FR-1874/S5}
- **GIVEN** a stored index whose entry for an unchanged file was altered
- **WHEN** the index is rebuilt, then a file is changed, then a file is deleted
- **THEN** the unchanged file keeps its stored entry, the changed file is parsed again and the deleted file is gone

#### Scenario: bounded answers and a damaged index {#coding-loop/FR-1874/S6}
- **GIVEN** 30 test files naming one module and an index file holding text that is not a term
- **WHEN** the module and an empty query are asked
- **THEN** the index is rebuilt, the tests section shows 12 rows and `... 19 more`, the answer has at most 40 lines and the empty query prints the usage line

#### Scenario: aliases and arity {#coding-loop/FR-1874/S7}
- **GIVEN** a file with a group alias, an `as:` alias and a function with a map, list and plain argument
- **WHEN** it is parsed
- **THEN** its calls hold the fully qualified `Module.function` names and the function's arity is 3

### Requirement: `coding-loop/FR-1875` - the coder prompt names the code index command

The coder system prompt's `<long_jobs>` block SHALL tell the coder to find
code with `mix lagrange.where QUERY` before a grep. The task SHALL be the
loop's `Mix.Tasks.Lagrange.Where`.

#### Scenario: the prompt names the command {#coding-loop/FR-1875/S1}
- **GIVEN** the coder system prompt
- **WHEN** it is read
- **THEN** it names `mix lagrange.where QUERY` and "before a grep", and the task resolves to `Mix.Tasks.Lagrange.Where`
