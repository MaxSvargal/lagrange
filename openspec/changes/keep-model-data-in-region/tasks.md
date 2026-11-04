## 1. Classes

- [ ] 1.1 Add a `data_classes` section to the `Lagrange.Resource` extension (`classify :attribute, :class`) with an info reader, and a verifier that rejects an attribute the resource does not define; verify with `mix test` in `packages/lagrange_resource` over a fixture resource; oracle: without the verifier, `classify :nope, :personal` compiles.
- [ ] 1.2 Let a `Lagrange.Engine.Roles.Method` call's variable name its source as `{Resource, :attribute}` and give each call `sends:`, default `[]`; `Lagrange.Engine.Prompt.Template` fails before Liquid runs on a variable whose class `sends` does not list, naming the variable and the class; verify `model-access/FR-064/S3`; oracle: checking only root variables lets `counterparty.phone` render.

## 2. Jurisdiction

- [ ] 2.1 Add the region map (`:us`, `:eu`, `:ru`) to `Lagrange.ModelAccess.Providers`, a jurisdiction for each binding (`:anthropic` is `:us`, `:bedrock` and `:vertex` by region, the adapter from its environment), and a boot check on the model access extension that names an unmapped region; verify `model-access/FR-063/S1` and `S2`; oracle: defaulting an unmapped region to `:us` lets S2's boot pass.

## 3. Residency

- [ ] 3.1 Add `Lagrange.ModelAccess.Residency` (one row per tenant and data class, `declare` as an upsert on that identity, `read`, `withdraw`), its policies and its migration; verify with `mix ash.codegen --check` and a tenant isolation test that one tenant cannot read another's rows; oracle: an identity without `tenant_id` makes a second tenant's `declare` of `:personal` overwrite the first's.
- [ ] 3.2 Add the candidate-bindings and residency callbacks to the `Lagrange.Engine.Models` port, read both in `Lagrange.Engine.Profiles.Loader.context/2`, and filter candidates in `Lagrange.Engine.Profiles.resolve/2` after the plan cap clamp, returning `:no_resident_provider` with the classes and allowed jurisdictions before the backend starts; verify `model-access/FR-064/S1` and `S2`; oracle: keeping the tier's own binding when no candidate passes sends S2's request to the `:us` stub.

## 4. Adapter

- [ ] 4.1 Add a `tool_use` guarantee to `Lagrange.ModelAccess.Backend`, stated for every row and every media provider's `guarantees/0`; verify with `test/lagrange/model_access/promoted/the_guarantee_ledger_stays_total_test.exs`; oracle: leaving `tool_use` out of one media provider fails that test.
- [ ] 4.2 Add the OpenAI-compatible `Api.Provider`, which translates the request to chat completions and maps usage to `input_tokens` and `output_tokens`, its `:openai_compatible` guarantee row, and dispatch in `Lagrange.ModelAccess.Api` on the resolved binding's provider; verify `model-access/FR-065/S1`; oracle: mapping `completion_tokens` to `input_tokens` records 300 input tokens.
- [ ] 4.3 Make resolution drop a candidate whose row does not provide a guarantee the step needs, `tool_use` for a step that calls tools, and name it in the `:no_resident_provider` failure; verify `model-access/FR-065/S2`; oracle: checking only the jurisdiction resolves the tool step to the adapter.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `openspec validate keep-model-data-in-region --strict`.
