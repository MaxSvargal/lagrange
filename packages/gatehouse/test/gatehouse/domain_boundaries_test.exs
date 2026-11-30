defmodule Gatehouse.DomainBoundariesTest do
  @moduledoc """
  `verification/FR-1252`: the product preset fails an Ash domain with no
  boundary, a project without the boundary compiler and a relationship to a
  resource another domain does not export, until a row lists it once.
  """
  # protects: verification/FR-1252
  use ExUnit.Case, async: true

  alias Gatehouse.DomainBoundaries

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mix "defmodule Shop.MixProject do\n  def project, do: [compilers: [:boundary | Mix.compilers()]]\nend\n"

  defp domain(name, boundary),
    do: "defmodule #{name} do\n  #{boundary}\n  use Ash.Domain\nend\n"

  defp line(destination) do
    """
    defmodule Shop.Stock.Line do
      use Ash.Resource, domain: Shop.Stock

      relationships do
        belongs_to :order, #{destination}
      end
    end
    """
  end

  defp tree(dir, files) do
    for {path, text} <- Map.merge(%{".gatehouse.exs" => "[]\n", "mix.exs" => @mix}, files) do
      path = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, text)
    end

    dir
  end

  @sound "use Boundary, top_level?: true, exports: [Item]"

  @tag subject: "verification/FR-1252/a-domain-without-a-boundary"
  test "a domain with no boundary is named, and a project without the compiler", %{tmp_dir: dir} do
    tree(dir, %{"lib/shop/stock.ex" => domain("Shop.Stock", @sound)})
    assert :ok = DomainBoundaries.run(dir)

    tree(dir, %{"lib/shop/sales.ex" => domain("Shop.Sales", "")})
    assert {:error, message} = DomainBoundaries.run(dir)
    assert message =~ "lib/shop/sales.ex: an Ash domain with no `use Boundary"
    refute message =~ "stock.ex"

    tree(dir, %{"mix.exs" => "defmodule Shop.MixProject do\nend\n"})
    assert {:error, message} = DomainBoundaries.run(dir)
    assert message =~ "lib/shop/stock.ex: mix.exs does not run the boundary compiler"
  end

  @tag subject: "verification/FR-1252/an-app-of-an-umbrella"
  test "an umbrella app's domain is read against its own mix.exs", %{tmp_dir: dir} do
    tree(dir, %{"apps/shop/lib/stock.ex" => domain("Shop.Stock", @sound)})
    assert {:error, message} = DomainBoundaries.run(dir)
    assert message =~ "apps/shop/mix.exs does not run the boundary compiler"

    tree(dir, %{"apps/shop/mix.exs" => @mix})
    assert :ok = DomainBoundaries.run(dir)
  end

  @tag subject: "verification/FR-1252/a-relationship-to-an-unexported-resource"
  test "a relationship to a resource its domain does not export is named", %{tmp_dir: dir} do
    tree(dir, %{
      "lib/shop/stock.ex" => domain("Shop.Stock", @sound),
      "lib/shop/sales.ex" =>
        domain("Shop.Sales", "use Boundary, top_level?: true, exports: [Receipt]"),
      "lib/shop/line.ex" => line("Shop.Sales.Order")
    })

    assert {:error, message} = DomainBoundaries.run(dir)

    assert message =~
             "lib/shop/line.ex: a relationship to Shop.Sales.Order, which Shop.Sales does not export"

    tree(dir, %{"lib/shop/line.ex" => line("Shop.Sales.Receipt")})
    assert :ok = DomainBoundaries.run(dir)

    tree(dir, %{"lib/shop/line.ex" => line("Shop.Stock.Count")})
    assert :ok = DomainBoundaries.run(dir)

    tree(dir, %{
      "lib/shop/sales.ex" => domain("Shop.Sales", "use Boundary, check: [in: false, out: false]"),
      "lib/shop/line.ex" => line("Shop.Sales.Order")
    })

    assert :ok = DomainBoundaries.run(dir)
  end

  @tag subject: "verification/FR-1252/a-row-lists-it-once"
  test "a row with a reason exempts its file or directory, and one without does not", %{
    tmp_dir: dir
  } do
    tree(dir, %{"lib/shop/sales.ex" => domain("Shop.Sales", "")})

    tree(dir, %{"boundary_exemptions.tsv" => "lib/shop/sales.ex\t\n"})
    assert {:error, _message} = DomainBoundaries.run(dir)

    for row <- ["lib/shop/sales.ex", "lib/shop"] do
      tree(dir, %{"boundary_exemptions.tsv" => "#{row}\tcalled by every domain today\n"})
      assert :ok = DomainBoundaries.run(dir)
    end
  end

  @tag subject: "verification/FR-1252/the-product-preset-runs-it"
  test "the product preset runs the step in precommit and prepush" do
    for gate <- [:precommit, :prepush],
        do: assert(:domain_boundaries in Gatehouse.Preset.steps(:product, gate))

    step = Gatehouse.Steps.step(:domain_boundaries)
    assert step.name == "domain_boundaries"
    assert step.checks =~ "verification/FR-1252"
  end
end
