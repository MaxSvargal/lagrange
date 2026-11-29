defmodule Gatehouse.OpenSpec.Gen.Change do
  @moduledoc """
  The skeleton of a draft change (`mix lagrange.gen.change`): metadata,
  proposal with its Why/Metric/Impact sections, design with an `## Evidence`
  section, tasks naming the test first, one delta spec with requirement ids
  from `Gatehouse.OpenSpec.IdNext`, `proposed/contract.yaml` keyed to them,
  and a test stub per requirement that fails until written.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Gen

  @doc false
  @spec plan(String.t(), keyword()) :: {:ok, Gen.plan(), [String.t()]} | {:error, String.t()}
  def plan(name, opts) do
    name = Gen.kebab(name)
    cap = opts[:capability] || "coding-loop"
    n = opts[:requirements] || 1
    app = opts[:app] || "lagrange_loop"
    test = opts[:test] || "packages/#{app}/test/#{Gen.snake(name)}_test.exs"
    dir = "openspec/changes/#{name}"

    with {:ok, ids} <- Gen.ids(cap, n, opts) do
      {:ok,
       %{
         files: [
           {"#{dir}/.openspec.yaml", metadata(opts)},
           {"#{dir}/proposal.md", proposal(name, cap, ids, test)},
           {"#{dir}/design.md", design()},
           {"#{dir}/tasks.md", tasks(name, ids, test)},
           {"#{dir}/specs/#{cap}/spec.md", spec(ids)},
           {"#{dir}/proposed/contract.yaml", contract(ids, test, app)},
           {test, test_source(test, ids)}
         ],
         left: [
           "proposal.md: the owner quote (translated), the evidence with backticked path:line you opened, Metric numbers",
           "design.md: the Evidence section and the decisions",
           "specs/#{cap}/spec.md: titles, SHALL text and GIVEN/WHEN/THEN of #{Enum.join(ids, ", ")}",
           "tasks.md: the Fault-injection plan of each test task",
           "#{test}: replace each flunk with the scenario body",
           "run mix gatehouse.openspec.ids and mix openspec.check, then validate #{name} --strict"
         ],
         spec: nil
       }, ids}
    end
  end

  defp metadata(opts) do
    """
    schema: lagrange
    created: #{Date.to_iso8601(opts[:today])}
    status: draft
    level: #{opts[:level] || "process"}
    depends_on: []
    blast_radius: contained
    autonomy: attended
    stream: #{opts[:stream] || "runtime"}
    origin: agent
    """
  end

  defp proposal(name, cap, ids, test) do
    """
    ## Why

    TODO: the owner's words (translated) and the evidence with a backticked `path:line` you opened. See design.md, Evidence.

    ## What Changes

    #{Enum.map_join(ids, "\n", &"- **`#{&1}`: TODO one line.**")}

    ## Capabilities

    ### New Capabilities

    None.

    ### Modified Capabilities

    - `#{cap}`: #{Enum.join(ids, ", ")} (added).

    ## Non-Goals

    - TODO

    ## Metric

    - TODO: the number now, the target.

    ## Impact

    - `#{test}`: the tests of #{name}.
    """
  end

  defp design do
    """
    ## Context

    TODO

    ## Evidence

    - TODO: a command or file you opened, with its output.

    ## Goals / Non-Goals

    TODO

    ## Decisions

    - **D1. TODO.**

    ## Risks / Trade-offs

    - [TODO] -> TODO
    """
  end

  defp tasks(name, ids, test) do
    """
    ## 1. Behaviour (`#{Enum.join(ids, "`, `")}`)

    - [ ] 1.1 Write #{Enum.map_join(ids, ", ", &"`#{&1}/S1`")} first in `#{test}`, red on the base. Then TODO the code. Fault-injection plan: TODO. {tokens: 40000}
      Verify: TODO focused test command green (run on 178).

    ## 2. Gates

    - [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate #{name} --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
    """
  end

  defp spec(ids) do
    "## ADDED Requirements\n\n" <>
      Enum.map_join(ids, "\n", &Gen.requirement(&1, "TODO title", "TODO: the system SHALL ..."))
  end

  defp contract(ids, test, app) do
    rows = Enum.map_join(ids, "\n", &"  - id: #{&1}/S1\n    test: #{test}\n    app: #{app}")

    "status: draft\nlevel: process\nversion: 1\n\nrequires: []\n\nresources: []\n\nscenarios:\n" <>
      rows <> "\n"
  end

  defp test_source(test, ids) do
    module = test |> Path.basename(".exs") |> Gen.camel()

    "defmodule #{module} do\n  use ExUnit.Case, async: true\n" <>
      Enum.map_join(ids, "", fn id ->
        "\n  @tag scenario: \"#{id}/S1\"\n  test \"#{id}/S1\" do\n    flunk(\"body not written: #{id}/S1\")\n  end\n"
      end) <> "end\n"
  end
end
