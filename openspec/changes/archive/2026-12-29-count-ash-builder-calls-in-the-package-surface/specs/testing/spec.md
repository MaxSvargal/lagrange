## ADDED Requirements

Reason (`testing/FR-305`): the package surface's call data cannot say which
action a builder call reaches, ignores `{M, :f, args}` references and
names callers by module only.

### Requirement: `testing/FR-1256` — Ash builder calls and MFA tuples count as calls

`Callers.read/1` SHALL count a call to `Ash.Changeset.for_create/4`,
`for_update/4`, `for_destroy/4`, `for_action/4`, `Ash.Query.for_read/4`
and `Ash.ActionInput.for_action/4` whose action argument is a literal atom
and whose subject resolves to a resource module as a call to that action
of that resource, under `actions:`, and SHALL list a builder it cannot
resolve under `ambiguous:` with its caller node. It SHALL NOT count calls
inside `Ash.can?` or `Ash.can`. It SHALL read a literal `{Module, :name,
args}` of a scanned module, with `args` a list, as a call to every
`Module.name` of arity at least `length(args)`, and with `args` not a
list as a call to every arity; a tuple whose module is not scanned adds no
call.

#### Scenario: a builder names an action {#testing/FR-1256/S1}
- **GIVEN** a module that calls `Ash.Changeset.for_create(Post, :publish, params)` and another that passes a variable as the action
- **WHEN** the callers are read
- **THEN** the first is a caller of the `publish` action of `Post`, and the second is listed under `ambiguous:` and counts for no action

#### Scenario: a permission check runs nothing {#testing/FR-1256/S2}
- **WHEN** a module calls `Ash.can?({Post, :publish}, actor)` and nothing else
- **THEN** `publish` has no caller

#### Scenario: a tuple reference counts {#testing/FR-1256/S3}
- **GIVEN** a module holding `{Worker, :run, [1]}`, with `Worker.run/2` defined, and a module holding `{:ok, :done, []}`
- **WHEN** the callers are read
- **THEN** the first module calls `Worker.run/2` and the second adds no call

### Requirement: `testing/FR-1257` — the call graph has nodes with arity and lines

`Callers.read/1` SHALL return, beside `modules` and `calls` unchanged, a
`graph` whose nodes are `{module, name, arity}` and whose edges run from
the calling node to the called `{module, name, arity}`, each edge with the
source lines of its calls. A call in a macro-expanded clause SHALL belong
to the node of the function that expanded it.

#### Scenario: an edge names the calling function and line {#testing/FR-1257/S1}
- **WHEN** `A.f/1` calls `B.g/2` on line 12
- **THEN** the graph holds the edge `{A, :f, 1}` to `{B, :g, 2}` with line 12, and `calls` still lists `A` as a caller of `{B, :g, 2}`

#### Scenario: a local call is an edge {#testing/FR-1257/S2}
- **WHEN** `A.f/1` calls its own private `h/0`
- **THEN** the graph holds the edge `{A, :f, 1}` to `{A, :h, 0}`

### Requirement: `testing/FR-1258` — a facade rule is config

`package_surface:` SHALL take `facades:`, the modules (with their
submodules) that may call a namespace, `from:` the namespace, `exempt:`
further modules, and `routes:` a list of `{prefix, facade}`. The surface
step SHALL fail on a `lib/` module outside `facades:` and `exempt:` that
calls or captures a function of `from:` or a submodule, naming the file,
the line, the call and the facade of the longest matching route, or the
`default_route:` when none matches. Test modules SHALL NOT be read. With
no `facades:` key the step SHALL behave as before.

#### Scenario: a call outside a facade fails {#testing/FR-1258/S1}
- **GIVEN** `facades:` with one facade module of a product, `from: "Lagrange"`, a route from `"Lagrange.Resource"` to that facade and a page module under `lib/` that calls `Lagrange.Resource.get/1`
- **WHEN** the surface step runs
- **THEN** it fails naming the page module, its file and line, the call and the facade

#### Scenario: a facade, an exempt module and a test pass {#testing/FR-1258/S2}
- **WHEN** a submodule of the facade, an `exempt:` module and a test module each call `Lagrange.Resource.get/1`
- **THEN** the step reports nothing for them

#### Scenario: a capture counts {#testing/FR-1258/S3}
- **WHEN** a module outside the facades holds `&Lagrange.Resource.get/1`
- **THEN** the step fails on it
