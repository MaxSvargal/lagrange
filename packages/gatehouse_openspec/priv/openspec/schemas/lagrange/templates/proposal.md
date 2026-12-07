## Why

<!-- Explain the motivation for this change. What problem does this solve? Why now? -->

## What Changes

<!-- Describe what will change. Be specific about new capabilities, modifications, or removals. -->

## Capabilities

### New Capabilities
<!-- Capabilities being introduced. Use kebab-case for path segments you introduce
     (e.g., user-auth or identity/user-auth) that follow the project's existing
     spec organization. Each creates specs/<capability-path>/spec.md. -->
- `<capability-path>`: <brief description of what this capability covers>

### Modified Capabilities
<!-- Existing capabilities whose REQUIREMENTS are changing (not just implementation).
     Only list here if spec-level behavior changes. Each needs a delta spec file.
     Use the exact existing path under openspec/specs/. Leave empty if no requirement
     changes. A change with no capabilities at all (pure refactor, tooling, docs)
     must set `skip_specs: true` in its .openspec.yaml - openspec validate rejects
     a zero-delta change without that marker. Do not invent a requirement just to
     satisfy validation. -->
- `<existing-capability-path>`: <what requirement is changing>

## Impact

<!-- Affected code, APIs, dependencies, systems -->

## Consumers

<!-- Only at `level: platform` (Principle XIII); delete at any other level.
     Two consumers, or one and a `Generic:` line, the first an existing file
     of its first consumer in backticks; or the text `one (incubating)` with
     no packages/<name>/lib path in this change. -->
- <first product>: `<path to the code that uses it>`
- <second product>: <what it needs>

Generic: <instead of a second bullet: a different product's use, and why the part names no product concept and is mechanism, not policy>

Cost: <what the package adds: modules, options, functions>
Escape hatch: <how a product drops below the primitive without forking it>
