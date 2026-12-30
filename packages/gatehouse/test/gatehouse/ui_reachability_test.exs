defmodule Gatehouse.UiReachabilityTest do
  @moduledoc """
  `verification/FR-9162` to `verification/FR-9165` over a fixture product
  compiled here: an Ash domain, a UI declaration shaped like `ash_sdui`'s,
  LiveViews, a router and a task, read from their own bytecode.
  """
  # protects: verification/FR-9162, verification/FR-9163, verification/FR-9164, verification/FR-9165
  # guards: the walk reads compiled bytecode, so the fixture is compiled source, not data
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules
  alias Gatehouse.UiReachability
  alias Gatehouse.UiReachability.{Calls, Declarations}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @product ~S"""
  defmodule UiReach.Sdui do
    @moduledoc false
    defmodule Intent do
      @moduledoc false
      defstruct [:name, :target, :__spark_metadata__]
    end

    defmodule View do
      @moduledoc false
      defstruct [:name, :recipe, :action, :read_action, :__spark_metadata__]
    end

    defmodule Field do
      @moduledoc false
      defstruct [:name, :relationship, :read_action, :__spark_metadata__]
    end

    @intent %Spark.Dsl.Entity{
      name: :ui_intent,
      target: Intent,
      args: [:name],
      schema: [name: [type: :atom, required: true], target: [type: :any]]
    }
    @view %Spark.Dsl.Entity{
      name: :view,
      target: View,
      args: [:name],
      schema: [name: [type: :atom, required: true], action: [type: :atom], read_action: [type: :atom]]
    }
    @field %Spark.Dsl.Entity{
      name: :ui_field,
      target: Field,
      args: [:name],
      schema: [name: [type: :atom, required: true], relationship: [type: :atom], read_action: [type: :atom]]
    }
    @sdui %Spark.Dsl.Section{
      name: :sdui,
      entities: [@intent, @view, @field],
      schema: [for_resource: [type: :atom]]
    }
    use Spark.Dsl.Extension, sections: [@sdui]
  end

  defmodule UiReach.Customer do
    @moduledoc false
    use Ash.Resource, domain: UiReach.Domain, validate_domain_inclusion?: false

    attributes do
      uuid_primary_key(:id)
    end

    actions do
      defaults([:read])
      read(:lookup)
      create(:register)
      update(:merge)
    end
  end

  defmodule UiReach.Order do
    @moduledoc false
    use Ash.Resource,
      domain: UiReach.Domain,
      validate_domain_inclusion?: false,
      extensions: [UiReach.Sdui]

    attributes do
      uuid_primary_key(:id)
    end

    relationships do
      belongs_to(:customer, UiReach.Customer)
    end

    actions do
      defaults([:read, :create])
      read(:search)
      update(:cancel)
      update(:ship)
      update(:forgotten)
    end

    sdui do
      ui_intent(:cancel)
      ui_intent(:dispatch, target: {:ash_action, :ship})
      view(:index, read_action: :search)
      view(:new)
      ui_field(:customer_id, relationship: :customer, read_action: :lookup)
    end
  end

  defmodule UiReach.Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(UiReach.Order)
      resource(UiReach.Customer)
    end
  end

  defmodule UiReachWeb.Router do
    @moduledoc false
    def __routes__ do
      [
        live("/", UiReachWeb.HomeLive),
        live("/orders", UiReachWeb.OrdersLive),
        live("/customers/new", UiReachWeb.CustomerFormLive),
        live("/customers/:id", UiReachWeb.CustomerLive),
        live("/island/a", UiReachWeb.IslandLive),
        live("/island/b", UiReachWeb.IslandLive),
        live("/probe", UiReachWeb.ProbeLive),
        %{verb: :*, path: "/api", plug: UiReachWeb.Api, metadata: %{}}
      ]
    end

    defp live(path, module) do
      %{
        verb: :get,
        path: path,
        plug: Phoenix.LiveView.Plug,
        metadata: %{phoenix_live_view: {module, :index, [], %{extra: %{}}}}
      }
    end
  end

  defmodule UiReachWeb.HomeLive do
    @moduledoc false
    def mount(_params, _session, socket), do: {:ok, socket}

    def __phoenix_verify_routes__(_), do: [%{__struct__: Phoenix.VerifiedRoutes, test_path: "/customers/new?from=home"}]
  end

  defmodule UiReachWeb.OrdersLive do
    @moduledoc false
    def mount(_params, _session, socket), do: {:ok, Map.put(socket, :ui, UiReach.Order)}
  end

  defmodule UiReachWeb.CustomerFormLive do
    @moduledoc false
    def mount(_params, _session, socket), do: {:ok, socket}

    def handle_event("save", params, socket),
      do: {:noreply, Map.put(socket, :form, Ash.Changeset.for_create(UiReach.Customer, :register, params))}
  end

  defmodule UiReachWeb.CustomerLive do
    @moduledoc false
    def mount(_params, _session, socket), do: {:ok, socket}
  end

  defmodule UiReachWeb.IslandLive do
    @moduledoc false
    def mount(_params, _session, socket), do: {:ok, socket}

    def __phoenix_verify_routes__(_),
      do: [
        %{__struct__: Phoenix.VerifiedRoutes, test_path: "/island/a"},
        %{__struct__: Phoenix.VerifiedRoutes, test_path: "/island/b"}
      ]
  end

  defmodule Mix.Tasks.UiReach.Purge do
    @moduledoc false
    def run(order), do: Ash.Changeset.for_update(order, :forgotten, %{})
  end
  """

  @probe ~S"""
  defmodule UiReachWeb.ProbeLive do
    @moduledoc false
    def mount(_params, _session, socket), do: {:ok, socket}
  end
  """

  setup_all do
    debug_info = Code.get_compiler_option(:debug_info)
    Code.put_compiler_option(:debug_info, true)

    try do
      %{
        beams:
          Code.compile_string(@product, "lib/ui_reach.ex") ++
            Code.compile_string(@probe, "test/support/probe.ex")
      }
    after
      Code.put_compiler_option(:debug_info, debug_info)
    end
  end

  defp check(beams, extra \\ %{}) do
    %{
      beams: beams,
      domains: [UiReach.Domain],
      routers: [UiReachWeb.Router],
      navigation: [],
      rows: "",
      base_rows: nil,
      change_ids: ["close-the-merge-debt"]
    }
    |> Map.merge(extra)
    |> UiReachability.check()
  end

  defp targets(result, code),
    do: for(%{code: ^code, target: target} <- result.findings, do: target)

  @tag subject: ["verification/FR-9163/S1", "verification/FR-9163/a-declared-action-is-reached"]
  test "every action the UI declaration targets is reached, with no screen code calling it", %{
    beams: beams
  } do
    declared = Declarations.calls(UiReach.Order)
    unreached = targets(check(beams), :action_unreachable)

    assert declared != []
    for {resource, action} <- declared, do: refute("#{inspect(resource)}##{action}" in unreached)

    assert MapSet.new(declared) ==
             MapSet.new([
               {UiReach.Order, :cancel},
               {UiReach.Order, :ship},
               {UiReach.Order, :search},
               {UiReach.Order, :create},
               {UiReach.Customer, :lookup}
             ])
  end

  @tag subject: [
         "verification/FR-9163/S2",
         "verification/FR-9163/a-derived-screen-route-is-reached"
       ]
  test "a LiveView that mounts a UI declaration is reached without navigation", %{beams: beams} do
    refute "route /orders" in targets(check(beams), :route_unreachable)
  end

  @tag subject: [
         "verification/FR-9162/S1",
         "verification/FR-9162/an-unlisted-action-no-screen-calls"
       ]
  test "an action no screen calls and no row lists is named with its resource file", %{
    beams: beams
  } do
    result = check(beams)
    unreached = targets(result, :action_unreachable)

    assert "UiReach.Customer#merge" in unreached
    assert "UiReach.Order#forgotten" in unreached
    refute "UiReach.Customer#register" in unreached

    assert %{file: "lib/ui_reach.ex", message: message} =
             Enum.find(result.findings, &(&1.target == "UiReach.Customer#merge"))

    assert message =~ "no screen calls this action"
  end

  @tag subject: [
         "verification/FR-9164/S1",
         "verification/FR-9164/S2",
         "verification/FR-9164/an-island-of-screens"
       ]
  test "a route reached by a link from a reachable screen holds; an island and an unlinked route do not",
       %{beams: beams} do
    unreachable = targets(check(beams), :route_unreachable)

    refute "route /customers/new" in unreachable
    assert "route /customers/:id" in unreachable
    assert "route /island/a" in unreachable and "route /island/b" in unreachable
    refute "route /probe" in unreachable

    result = check(beams, %{navigation: ["/customers/7", "/nowhere"]})
    refute "route /customers/:id" in targets(result, :route_unreachable)
    assert targets(result, :navigation_path_unknown) == ["/nowhere"]
  end

  @rows """
  # operator and public rows
  UiReach.Order#forgotten | operator | Mix.Tasks.UiReach.Purge | an operator purges old orders by hand
  task Mix.Tasks.UiReach.Purge | operator | - | an operator purges old orders by hand
  route /customers/:id | public | - | the customer page opens from a mailed link
  UiReach.Order#cancel | debt | close-the-merge-debt | a debt row for an action a screen reaches
  UiReach.Customer#merge | debt | close-the-merge-debt | merging comes with the merge screen
  UiReach.Customer#read | debt | no-such-change | reading comes with the list screen
  UiReach.Order#read | dispatch | UiReachWeb.HomeLive | home reads it by a name in a variable
  UiReach.Order#nothing | debt | close-the-merge-debt | an action the resource does not have
  route /island/a | public
  """

  @tag subject: ["verification/FR-9165/S1", "verification/FR-9165/the-rows-are-checked"]
  test "each row is checked: its form, its target, its staleness, its proof and its debt", %{
    beams: beams
  } do
    result = check(beams, %{rows: [{"config/ui_reachability/shop.txt", @rows}], base_rows: ""})
    codes = Map.new(result.findings, &{&1.target, &1.code})

    assert codes["UiReach.Order#forgotten"] == nil
    assert codes["task Mix.Tasks.UiReach.Purge"] == nil
    assert codes["route /customers/:id"] == nil
    assert codes["UiReach.Order#cancel"] == :row_stale
    assert codes["UiReach.Customer#merge"] == :debt_added

    assert :row_unknown_change in for(
             %{target: "UiReach.Customer#read", code: code} <- result.findings,
             do: code
           )

    assert codes["UiReach.Order#read"] == :row_via_unproven
    assert codes["UiReach.Order#nothing"] == :row_unknown_target

    assert %{file: "config/ui_reachability/shop.txt", line: 10} =
             Enum.find(result.findings, &(&1.code == :row_malformed))

    held =
      check(beams, %{
        rows: @rows,
        base_rows: "UiReach.Customer#merge | debt | close-the-merge-debt | merging later"
      })

    refute :debt_added in for(
             %{target: "UiReach.Customer#merge", code: code} <- held.findings,
             do: code
           )

    assert Enum.any?(held.notes, &(&1.message =~ "UiReach.Order#forgotten | operator"))
  end

  @tag subject: ["verification/FR-9165/S2", "verification/FR-9165/an-unlisted-task"]
  test "a task of lib/ without a row is named", %{beams: beams} do
    assert targets(check(beams), :task_undeclared) == ["task Mix.Tasks.UiReach.Purge"]
  end

  @tag subject: [
         "verification/FR-9162/S2",
         "verification/FR-9162/the-rule-is-off-without-its-section"
       ]
  test "the source rule is silent without its section and reads the product's rows with it",
       %{beams: beams, tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), "[]\n")
    assert SourceRules.findings([SourceRules.UiReachability], dir, config_root: dir) == []

    File.mkdir_p!(Path.join(dir, "config/ui_reachability"))
    File.write!(Path.join(dir, "config/ui_reachability/shop.txt"), "route /island/a | public\n")

    found =
      SourceRules.UiReachability.findings(dir, [routers: [UiReachWeb.Router]], beams, [
        UiReach.Domain
      ])

    assert %{file: "config/ui_reachability/shop.txt", line: 1} =
             Enum.find(found, &(&1.message =~ "four columns"))

    assert Enum.any?(
             found,
             &(&1.file == "lib/ui_reach.ex" and &1.message =~ "UiReach.Customer#merge")
           )
  end

  @graph ~S"""
  defmodule UiReach.Graph do
    @moduledoc false
    def checked(actor), do: Ash.can?({UiReach.Order, inner(actor)}, actor)
    def default(a, b \\ UiReach.Customer), do: {a, b}
    def named, do: {UiReach.Graph, :hidden, []}
    def captured, do: &Map.put/3
    defp hidden(a), do: inner(a)
    defp inner(a), do: a
    def keep(a), do: hidden(a)
    def names, do: UiReach.Order
    def asks(order), do: Ash.can?(cancel(Ash.Changeset.for_update(order, :forgotten, %{})), nil)
    def cancel(order), do: Ash.Changeset.for_update(order, :forgotten, %{})
  end
  """

  defp compiled(source) do
    kept = Code.get_compiler_option(:debug_info)
    Code.put_compiler_option(:debug_info, true)

    try do
      Code.compile_string(source, "lib/ui_reach_graph.ex")
    after
      Code.put_compiler_option(:debug_info, kept)
    end
  end

  @tag subject: "verification/FR-9162/the-edges-of-a-function"
  test "a permission check is not entered; a default argument, a named and a captured function are edges" do
    %{definitions: definitions, findings: []} = Calls.read(compiled(@graph))
    graph = Calls.graph(definitions)

    held = fn key, name, arity ->
      graph[key] |> Map.get({UiReach.Graph, name, arity}, MapSet.new()) |> Enum.sort()
    end

    assert held.(:edges, :checked, 1) == [{Ash, :can?, 2}]
    assert held.(:modules, :checked, 1) == []
    assert held.(:edges, :default, 1) == [{UiReach.Graph, :default, 2}]
    assert held.(:modules, :default, 1) == [UiReach.Customer]
    assert held.(:edges, :named, 0) == [{UiReach.Graph, :hidden, 1}]
    assert held.(:modules, :named, 0) == [UiReach.Graph]
    assert held.(:edges, :captured, 0) == [{Map, :put, 3}]
    assert held.(:modules, :captured, 0) == []
    assert held.(:modules, :names, 0) == [UiReach.Order]
    assert graph.edges[{UiReach.Graph, :names, 0}] == MapSet.new()

    assert Calls.actions(definitions, [UiReach.Domain]).calls == %{
             {UiReach.Graph, :cancel, 1} => MapSet.new([{UiReach.Order, :forgotten}])
           }
  end

  @tag subject: "verification/FR-9162/a-module-with-no-definitions"
  test "a module whose bytecode holds no definitions is a finding naming it" do
    [{module, binary}] = compiled("defmodule UiReach.Bare, do: def(run, do: UiReach.Order)")
    {:ok, {_module, bare}} = :beam_lib.strip(binary)
    read = Calls.read([{module, bare}])

    assert [%{code: :no_debug_info, target: "UiReach.Bare"}] = read.findings
    assert read.definitions == %{}
  end
end
