## Why

A generator's code is hard to change because it is not code. `sources.ex` holds 64 heredocs opening `defmodule MyApp`, and the payments installer holds 26 with 166 `#{}` substitutions, of which 154 are plain names. A heredoc is not formatted, compiled or reviewed as Elixir. A generated file breaking a product is found only when someone generates it. `repo.ex.eex` does not even parse.

## What Changes

- **Templates are plain `.ex` files under `priv`,** written as `MyApp`, formatted, parse-checked, and spelled by the existing `LagrangeApp.Naming.spell`.
- **A template compiles in a test.** A generated starter compiles under `--warnings-as-errors`, and each template that isn't reached by it parses at least.
- **Branches become files or variants.** `organizations?` and `cart?` are handled by variant files, where the difference is large, and small marked blocks otherwise.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: how generator templates are checked.

## Impact

- `lagrange_gen`: `sources.ex` and `priv/base` (20 eex). `lagrange_app`: `naming.ex`, `accounts.ex`.
- `lagrange_payments`: its install task. `lagrange_kernel`: 25 eex starter files.
- `ops/lib/starter.ex`, and `.formatter.exs` inputs.

## Non-Goals

- Dropping Igniter. It stays for edits to existing files.
- Changing what any generator produces. Output is byte-compared.
- Generators nobody calls, which get deleted rather than moved.

## Consumers

- Package authors editing templates. Products only see the generated output.
  Cost: nothing changes for a product.
  Escape hatch: not needed.
