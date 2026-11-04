## 1. Classes

- [x] 1.1 Let a `Lagrange.Engine.Roles.Method` call's variable name its source as a resource or `{Resource, :attribute}` and give each call `sends:`, default `[]`; an attribute marked `sensitive?` is `:personal`; rendering fails before Liquid runs on a variable path whose class `sends` does not list, naming the variable and the class; verify `model-access/FR-064/S3`; oracle: checking only root variables lets `counterparty.phone` render.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/prompt/data_class.ex -- `classes/2` for a resource path returned `[]`, checking root variables only
  Caught-by: packages/lagrange_engine/test/lagrange/engine/prompt_data_class_test.exs:18 -- "a call that sends nothing fails on a counterparty's phone, naming it and :personal"

## 2. Jurisdiction

- [x] 2.1 Add the region map (`:us`, `:eu`, `:ru`) to `Lagrange.ModelAccess.Providers`, a jurisdiction for each binding (`:anthropic` is `:us`, `:bedrock` and `:vertex` by region, the adapter from its environment), and a boot check on the model access extension that names an unmapped region; verify `model-access/FR-063/S1` and `S2`; oracle: defaulting an unmapped region to `:us` lets S2's boot pass.
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/providers.ex -- `region/2` returned `{:ok, :us}` for a region the map lacks
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/binding_jurisdiction_test.exs:46 -- "a Bedrock region the map lacks fails the boot check naming it"

## 3. Residency

- [x] 3.1 Read the deployment's residency (`config :lagrange_model_access, :residency`, data class to jurisdictions) in `Lagrange.ModelAccess.Config`, add the candidate-bindings and residency callbacks to the `Lagrange.Engine.Models` port, read both in `Lagrange.Engine.Profiles.Loader.context/2`, and filter candidates in `Lagrange.Engine.Profiles.resolve/2` after the plan cap clamp, so the launch refuses with `:no_resident_provider`, naming the classes and allowed jurisdictions, before the backend starts; verify `model-access/FR-064/S1` and `S2`; oracle: keeping the tier's own binding when no candidate passes sends S2's request to the `:us` stub.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/profiles.ex -- `launch/4` kept the tier's own binding and no refusal when `Residency.bind/2` found no candidate
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/resident_binding_test.exs:66 -- "only a :us binding: the step fails with :no_resident_provider and sends nothing"

## 4. Adapter

- [x] 4.1 Add the OpenAI-compatible `Api.Provider`, which translates the request to chat completions and maps usage to `input_tokens` and `output_tokens`, its `:openai_compatible` guarantee row, its catalog model marked `tools?: false`, and dispatch in `Lagrange.ModelAccess.Api` on the resolved binding's provider; verify `model-access/FR-065/S1`; oracle: mapping `completion_tokens` to `input_tokens` records 300 input tokens.
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/api/provider/openai_compatible.ex -- `reply/1` mapped `completion_tokens` to `input_tokens`
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/api/openai_compatible_test.exs:61 -- "a call returning 1200 input and 300 output tokens records them against the tenant"
- [x] 4.2 Make resolution drop a candidate whose catalog model does not support tool use for a step that calls tools, and name the missing tool use in the `:no_resident_provider` failure; verify `model-access/FR-065/S2`; oracle: checking only the jurisdiction resolves the tool step to the adapter.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/profiles/residency.ex -- `pick/5` took the first candidate in an allowed jurisdiction, ignoring tool use
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/resident_binding_test.exs:68 -- "a step that calls tools under a :ru-only residency fails naming the missing tool use"

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `openspec validate keep-model-data-in-region --strict`.
