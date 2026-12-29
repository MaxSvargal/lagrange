defmodule Gatehouse.CodeLinks.Rules do
  @moduledoc """
  The rules that derive a link of `Gatehouse.CodeLinks.Graph`
  (`testing/FR-12207`), each with the source its links name, the test that
  holds its fixture, and the recorded miss it fixes or the reader it moved from.
  """

  @graph "test/gatehouse/code_links/graph_test.exs"
  @declared "test/gatehouse/code_links/declared_test.exs"
  @kinds {@graph,
          "an implementation, a port and a configured module have the links of their kind"}

  @rules [
    %{
      name: :code,
      source: :compiler,
      fixture: {@graph, "each kind of code has the links of its row"},
      moved: "Gatehouse.Tests.Reach (testing/FR-1296)"
    },
    %{
      name: :no_record,
      source: :module,
      fixture: {@graph, "testing/FR-12205/S1 a file with no record is widened alone and named"},
      moved: "Gatehouse.Tests.Closure (testing/FR-001)"
    },
    %{
      name: :text,
      source: :source,
      fixture: {@graph, "each kind of code has the links of its row"},
      moved: "Gatehouse.Tests.Reach (testing/FR-1296)"
    },
    %{
      name: :port,
      source: :config,
      fixture: @kinds,
      moved: "Gatehouse.Tests.Closure (testing/FR-001)"
    },
    %{
      name: :configured,
      source: :config,
      fixture: @kinds,
      miss:
        {"packages/lagrange_engine/test/lagrange/engine/artifact_recorded_test.exs",
         "Lagrange.Accounts.ActorPersister"}
    },
    %{
      name: :finder,
      source: :declared,
      fixture:
        {@declared,
         "testing/FR-12204/S1 a finder links to the modules its query names and to no other"},
      miss:
        {"packages/lagrange_engine/test/promoted/specify_code_with_contracts_and_examples/property_test.exs",
         "Lagrange.Examples.Runner"}
    },
    %{
      name: :task,
      source: :source,
      fixture: {@declared, "a library's string links to a task where the code runs it"},
      moved: "Gatehouse.Tests.Reach (testing/FR-1296/S15)"
    },
    %{
      name: :step,
      source: :source,
      fixture:
        {@declared,
         "testing/FR-12204/S2 a step run by its name reaches its task and not the others of the table"},
      miss: {"packages/gatehouse/test/gatehouse/reported_edge_test.exs", "Gatehouse.Graph"}
    },
    %{
      name: :module_name,
      source: :source,
      fixture:
        {@declared, "testing/FR-12204/S3 a generator reaches the functions its template calls"},
      miss:
        {"packages/gatehouse/test/gatehouse/source_rules/telemetry_test.exs",
         "Gatehouse.SourceRules.Telemetry"}
    },
    %{
      name: :template,
      source: :source,
      fixture:
        {@declared, "testing/FR-12204/S3 a generator reaches the functions its template calls"},
      miss:
        {"packages/lagrange_kernel/test/mix/tasks/lagrange_gen_extension_test.exs",
         "Lagrange.Product.Installer"}
    }
  ]

  @type rule :: %{
          required(:name) => atom(),
          required(:source) => atom(),
          optional(:fixture) => {Path.t(), String.t()},
          optional(:miss) => {Path.t(), String.t()},
          optional(:moved) => String.t()
        }

  @doc "Every rule; the fixtures are named from the package."
  @spec all() :: [rule()]
  def all, do: @rules

  @doc false
  @spec lacking([rule()]) :: [{atom(), :fixture | :miss}]
  def lacking(rules) do
    for rule <- rules,
        {lack, keys} <- [fixture: [:fixture], miss: [:miss, :moved]],
        not Enum.any?(keys, &rule[&1]),
        do: {rule.name, lack}
  end
end
