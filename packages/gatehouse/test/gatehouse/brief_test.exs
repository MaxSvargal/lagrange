defmodule Shop.Orders.Order do
  @moduledoc false
  use Ash.Resource, domain: Shop.Orders.Domain, validate_domain_inclusion?: false

  attributes do
    uuid_primary_key(:id)
  end

  actions do
    defaults([:read, :destroy])
    create(:place)
  end
end

defmodule Shop.Orders.Note do
  @moduledoc false
  use Ash.Resource, domain: Shop.Orders.GrownDomain, validate_domain_inclusion?: false

  attributes do
    uuid_primary_key(:id)
  end

  actions do
    defaults([:read])
  end
end

defmodule Shop.Orders.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Shop.Orders.Order)
  end
end

defmodule Shop.Orders.GrownDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Shop.Orders.Order)
    resource(Shop.Orders.Note)
  end
end

defmodule Gatehouse.BriefTest do
  @moduledoc "`mix gatehouse.brief`: a context's facts, read from its declarations."
  use ExUnit.Case, async: true

  alias Gatehouse.{Brief, Step}

  defmodule Gate do
    @moduledoc false
    @behaviour Gatehouse.Gate

    def steps(:precommit) do
      [
        Gatehouse.Steps.step(:compile),
        Gatehouse.Steps.step(:format),
        step("orders.lint", "apps/shop/lib/shop/orders/**"),
        step("catalog.lint", "apps/shop/lib/shop/catalog/**")
      ]
    end

    def steps(_gate), do: []

    defp step(name, glob),
      do: %Step{name: name, paths: [glob], run: fn _ -> :ok end, fix: {:run, "mix #{name} --fix"}}
  end

  @modules [Shop, Shop.Orders, Shop.Orders.Pricing, Shop.Orders.Order, Shop.Orders.Domain]

  setup do
    root = Gatehouse.Fixture.write!("brief_project", "brief")
    on_exit(fn -> File.rm_rf!(root) end)
    {:ok, settings} = Brief.settings(root)
    %{settings: Keyword.put(settings, :modules, @modules)}
  end

  defp resources(brief),
    do: for(d <- brief.domains, r <- d.resources, into: %{}, do: {r.resource, r.actions})

  @tag scenario: "verification/FR-047/S1"
  test "verification/FR-047/S1 the brief lists the context's layer, rank, resources and the gates on its paths",
       %{settings: settings} do
    {:ok, brief} = Brief.brief("Shop.Orders", settings)

    assert {brief.layer, brief.rank} == {:l1, 2}
    assert brief.callees == ["Catalog"]
    assert brief.exports == ["Shop.Orders.Domain", "Shop.Orders.Order", "Shop.Orders.Pricing"]
    assert resources(brief) == %{"Shop.Orders.Order" => [:destroy, :read, :place]}
    assert brief.requirements == ["fixture-orders/FR-001"]

    assert brief.test_command ==
             "(cd apps/shop && mix test test/shop/orders test/shop/orders_test.exs)"

    assert Enum.map(brief.gates, & &1.step) == ["compile", "format", "orders.lint", "dead_paths"]

    assert Enum.find(brief.gates, &(&1.step == "orders.lint")).fix ==
             "run `mix orders.lint --fix`"

    text = Brief.to_text(brief, settings)
    assert text =~ "Orders: layer l1, rank 2"
    assert text =~ "Shop.Orders.Order: destroy, read, place"
    assert text =~ "  orders.lint (diff): run `mix orders.lint --fix`"
  end

  @tag scenario: "verification/FR-047/S2"
  test "verification/FR-047/S2 a resource added to a context's domain appears in its next brief",
       %{settings: settings} do
    {:ok, before} = Brief.brief("Orders", settings)
    refute Map.has_key?(resources(before), "Shop.Orders.Note")

    {:ok, brief} =
      Brief.brief("Orders", Keyword.update!(settings, :modules, &[Shop.Orders.GrownDomain | &1]))

    assert resources(brief)["Shop.Orders.Note"] == [:read]
  end

  @tag scenario: "verification/FR-047/S3"
  test "verification/FR-047/S3 an unknown context answers the declared names", %{
    settings: settings
  } do
    assert Brief.brief("Nowhere", settings) ==
             {:error, ["Catalog", "Orders", "Shop", "Storefront"]}
  end

  @tag scenario: "verification/FR-047/S4"
  test "verification/FR-047/S4 the brief prints as one JSON object with the same facts",
       %{settings: settings} do
    {:ok, brief} = Brief.brief("Orders", settings)
    json = brief |> Brief.to_json() |> JSON.decode!()

    assert json |> Map.keys() |> Enum.sort() ==
             ~w(callees context domains exports gates layer rank requirements test_command)

    assert json["layer"] == "l1"
    assert json["test_command"] == brief.test_command
    assert Enum.map(json["gates"], & &1["step"]) == Enum.map(brief.gates, & &1.step)

    assert [
             %{
               "domain" => "Shop.Orders.Domain",
               "resources" => [%{"actions" => ~w(destroy read place)}]
             }
           ] =
             json["domains"]
  end

  @tag subject: "Gatehouse.Brief.files/3/namespace-context-holds-files-beside"
  test "the namespace's own context holds the files beside the context directories",
       %{settings: settings} do
    assert Brief.files(settings, "Shop", ["Shop", "Orders", "Catalog"]) == [
             "apps/shop/lib/shop/mailer.ex"
           ]

    {:ok, brief} = Brief.brief("Storefront", settings)
    assert brief.test_command == nil
    assert Brief.to_text(brief, settings) =~ "Tests: none under apps/shop/test/shop"
  end

  @tag subject: "Gatehouse.Brief.promoted_tests/2/rows-naming-the-context"
  test "the tests carrying the context's promoted scenarios join its test command",
       %{settings: settings} do
    root = settings[:root]
    carried = "apps/shop/test/promoted/price_orders/priced_test.exs"
    other = "apps/shop/test/promoted/list_prices/listed_test.exs"

    for {path, body} <- [
          {carried, "Shop.Orders.Pricing.price(1)"},
          {other, "Shop.Catalog.Price.list()"},
          {"openspec/promoted.tsv",
           "# change\ttest\tlive\n" <>
             "2026-01-01-price-orders\tcontract/priced_test.exs\t#{carried}\n" <>
             "2026-01-01-list-prices\tcontract/listed_test.exs\t#{other}\n" <>
             "2026-01-01-gone\tcontract/gone_test.exs\tapps/shop/test/gone_test.exs\n"}
        ] do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), body)
    end

    assert Brief.promoted_tests(settings, "Orders") == [carried]
    assert Brief.promoted_tests(settings, "Shop") == []

    {:ok, brief} = Brief.brief("Orders", settings)

    assert brief.test_command ==
             "(cd apps/shop && mix test test/shop/orders test/shop/orders_test.exs " <>
               "test/promoted/price_orders/priced_test.exs)"
  end

  @tag subject: "Gatehouse.Brief.callees/2/follow-layer-rank"
  test "callees follow layer and rank; a context with no layer may call every other" do
    declaration = %{
      "A" => [layer: :l1, rank: 1],
      "B" => [layer: :l1, rank: 2],
      "C" => [layer: :l1, rank: 2],
      "F" => [layer: :l2],
      "P" => [layer: :l3],
      "N" => []
    }

    assert Brief.callees("B", declaration) == ["A"]
    assert Brief.callees("F", declaration) == ["A", "B", "C"]
    assert Brief.callees("P", declaration) == ["A", "B", "C", "F", "N"]
    assert Brief.callees("N", declaration) == ["A", "B", "C", "F", "P"]
  end

  @tag subject: "Gatehouse.Brief.requirements/2/headings-whose-sections-name"
  test "requirements are the headings whose sections name one of the modules" do
    spec = """
    ### Requirement: `webhooks/FR-001` — a delivery is signed

    `Shop.Webhooks.Signature` signs it.

    ### Requirement: `webhooks/FR-002` — elsewhere

    `Shop.WebhooksElse` is not ours.

    ### Requirement: An unnumbered rule

    `Shop.Webhooks` again.
    """

    assert Brief.requirements(["Shop.Webhooks", "Shop.Webhooks.Signature"], [{"webhooks", spec}]) ==
             ["webhooks/FR-001", "webhooks: An unnumbered rule"]
  end

  @tag subject: "Gatehouse.Brief.settings/1/no-brief-section-answers-declared"
  test "a project with no brief section answers the declared names", %{settings: settings} do
    File.write!(
      Path.join(settings[:root], ".gatehouse.exs"),
      ~s([graph: [namespace: Shop, contexts: "contexts.exs"]])
    )

    assert Brief.settings(settings[:root]) ==
             {:error, ["Catalog", "Orders", "Shop", "Storefront"]}
  end
end

defmodule Mix.Tasks.Gatehouse.BriefTest do
  @moduledoc "`mix gatehouse.brief` prints the brief, or the declared names and fails."
  use ExUnit.Case, async: true

  setup do
    root = Gatehouse.Fixture.write!("brief_project", "brief-task")
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root}
  end

  @tag scenario: "verification/FR-047/S3"
  test "verification/FR-047/S3 the task prints the declared names and fails on an unknown context",
       %{root: root} do
    error = assert_raise Mix.Error, fn -> Gatehouse.Brief.main(["Nowhere"], root) end

    assert error.message ==
             "unknown context; contexts.exs declares: Catalog, Orders, Shop, Storefront"
  end

  @tag scenario: "verification/FR-047/S4"
  test "verification/FR-047/S4 --json prints one JSON object", %{root: root} do
    Gatehouse.Brief.main(["Catalog", "--json"], root)
    assert_received {:mix_shell, :info, [json]}
    assert %{"context" => "Catalog", "layer" => "l1", "rank" => 1} = JSON.decode!(json)
  end

  @tag subject: "Gatehouse.Brief.main/2/no-brief-section-names-section"
  test "a project with no brief section is told the section and the declared names", %{root: root} do
    File.write!(
      Path.join(root, ".gatehouse.exs"),
      ~s([graph: [namespace: Shop, contexts: "contexts.exs"]])
    )

    error = assert_raise Mix.Error, fn -> Gatehouse.Brief.main(["Orders"], root) end
    assert error.message =~ "no `brief: [trees: [{app, lib}], tests: dir]` section"
    assert error.message =~ "Declared contexts: Catalog, Orders, Shop, Storefront"
  end
end
