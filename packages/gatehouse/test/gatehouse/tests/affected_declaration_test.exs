defmodule Gatehouse.Tests.AffectedDeclarationTest do
  @moduledoc """
  `testing/FR-1271`: a diff reruns the derived tests of the declarations it
  touched, not every derived test of the same suite, and a change of the
  kit's source reruns them all.
  """
  # protects: testing/FR-1271
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.{Affected, Closure, Derived, Recorder, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @suite "test/shop/laws_test.exs"
  @sales "test/shop/sales_test.exs"

  @files %{
    ".gatehouse.exs" =>
      "[tests: [sources: [\"{lib,test,test_kit}/**/*.ex\", \"packages/*/test_kit/**/*.ex\"], store: \"affected-declaration-passes\"]]\n",
    "mix.lock" => "%{}\n",
    "lib/shop/stock.ex" => """
    defmodule Shop.Stock do
      use Ash.Domain

      resources do
        resource Shop.Stock.Item
        resource Shop.Stock.Move
        resource Shop.Stock.Audit
      end
    end
    """,
    "lib/shop/stock/item.ex" => """
    defmodule Shop.Stock.Item do
      use Ash.Resource, domain: Shop.Stock

      changes do
        change Shop.Rounding
      end
    end
    """,
    "lib/shop/stock/move.ex" => """
    defmodule Shop.Stock.Move do
      use Ash.Resource, domain: Shop.Stock
    end
    """,
    "lib/shop/stock/audit.ex" => """
    defmodule Shop.Stock.Audit do
      use Ash.Resource, domain: Shop.Stock

      def items, do: Shop.Stock.list_items!()
    end
    """,
    "lib/shop/rounding.ex" => "defmodule Shop.Rounding do\nend\n",
    "test_kit/shop/kit.ex" => "defmodule Shop.Kit do\n  @behaviour LagrangeTestKit.Kit\nend\n",
    "test/shop/test_kit/records.ex" =>
      "defmodule Shop.Records do\n  def item, do: Shop.Stock.Item.build()\nend\n",
    "packages/store/test_kit/store/records.ex" =>
      "defmodule Store.Records do\n  def item, do: Shop.Stock.Item.build()\nend\n",
    "lib/shop/kits.ex" => "defmodule Shop.Kits do\n  defmacro __using__(_opts), do: nil\nend\n",
    "lib/shop/sales.ex" => """
    defmodule Shop.Sales do
      use Lagrange.Domain,
        boundary: [check: [in: false, out: false]]

      resources do
        resource Shop.Sales.Order
        resource Shop.Sales.Quote
      end
    end
    """,
    "lib/shop/sales/order.ex" => """
    defmodule Shop.Sales.Order do
      use Ash.Resource,
        otp_app: :shop,
        domain: Shop.Sales
    end
    """,
    "lib/shop/sales/quote.ex" => """
    defmodule Shop.Sales.Quote do
      use Ash.Resource, domain: Shop.Sales
    end
    """,
    "test/test_helper.exs" => "ExUnit.start()\n",
    @sales => """
    defmodule Shop.SalesTest do
      use Shop.Kits,
        product: Shop.Product,
        domain: Shop.Sales
    end
    """,
    @suite => """
    defmodule Shop.LawsTest do
      use Shop.Kits, domains: [Shop.Stock]
    end
    """
  }

  setup %{tmp_dir: dir} do
    GitFixture.repo!(dir, @files)
    {:ok, store: Path.join(dir, ".store/affected-declaration-passes")}
  end

  # What the affected run leaves out after `edits`, and the test files it selects.
  defp affected(dir, store, edits) do
    for {path, text} <- edits do
      case text do
        nil -> File.rm!(Path.join(dir, path))
        text -> File.write!(Path.join(dir, path), text)
      end
    end

    graph = Closure.build(dir, mode: :module)

    case Affected.select(dir, ["--since", "HEAD"], graph: graph, store: store) do
      :none ->
        {[], []}

      {:run, selection} ->
        run = selection.run |> File.read!() |> :erlang.binary_to_term()
        {run.derived_skip, selection.tests}
    end
  end

  # The outcome ExUnit gives a test of `declaration` under the run's filters.
  defp runs?(skip, declaration) do
    exclude = Derived.exclude(%{derived_skip: skip})
    tags = %{derived: declaration, test: :"test a law", case: __MODULE__}
    ExUnit.Filters.eval([], exclude, tags, []) == :ok
  end

  describe "testing/FR-1271/S1" do
    @describetag scenario: "testing/FR-1271/S1"

    @tag subject: "testing/FR-1271/S1/one-resource-changes"
    test "a change of one resource reruns its derived tests and not another's of its domain",
         %{tmp_dir: dir, store: store} do
      edit = @files["lib/shop/stock/move.ex"] <> "# touched\n"
      {skip, tests} = affected(dir, store, %{"lib/shop/stock/move.ex" => edit})

      assert tests == [@suite]
      assert runs?(skip, "Shop.Stock.Move")
      refute runs?(skip, "Shop.Stock.Item")
    end

    @tag subject: "testing/FR-1271/S1/a-module-a-declaration-names"
    test "a change of a module one resource names reruns that resource's",
         %{tmp_dir: dir, store: store} do
      edit = %{"lib/shop/rounding.ex" => "defmodule Shop.Rounding do\n  def x, do: 1\nend\n"}
      {skip, _tests} = affected(dir, store, edit)

      assert runs?(skip, "Shop.Stock.Item")
      refute runs?(skip, "Shop.Stock.Move")
    end

    @tag subject: "testing/FR-1271/S1/a-call-through-the-domain"
    test "a resource that calls its domain's code interface is in the closure of what it reaches",
         %{tmp_dir: dir, store: store} do
      edit = @files["lib/shop/stock/item.ex"] <> "# touched\n"
      {skip, _tests} = affected(dir, store, %{"lib/shop/stock/item.ex" => edit})

      assert runs?(skip, "Shop.Stock.Audit")
      refute runs?(skip, "Shop.Stock.Move")
    end

    @tag subject: "testing/FR-1271/S1/test-support-is-no-kit"
    test "a test kit that holds no kit, or a test's directory of that name, is no kit's source",
         %{tmp_dir: dir, store: store} do
      edit = @files["lib/shop/stock/item.ex"] <> "# touched\n"
      {skip, _tests} = affected(dir, store, %{"lib/shop/stock/item.ex" => edit})

      assert runs?(skip, "Shop.Stock.Item")
      refute runs?(skip, "Shop.Stock.Move")
    end

    @tag subject: "testing/FR-1271/S1/a-platform-domain"
    test "a domain that uses Lagrange.Domain names its declarations too", %{
      tmp_dir: dir,
      store: store
    } do
      edit = @files["lib/shop/sales/quote.ex"] <> "# touched\n"
      {skip, tests} = affected(dir, store, %{"lib/shop/sales/quote.ex" => edit})

      assert tests == [@sales]
      assert runs?(skip, "Shop.Sales.Quote")
      for name <- ~w(Sales.Order Stock.Item), do: refute(runs?(skip, "Shop." <> name))
    end

    @tag subject: "testing/FR-1271/S1/the-domain-changes"
    test "a change of the domain, a test or a deleted file leaves nothing out",
         %{tmp_dir: dir, store: store} do
      for edit <- [
            %{"lib/shop/stock.ex" => @files["lib/shop/stock.ex"] <> "# touched\n"},
            %{@suite => @files[@suite] <> "# touched\n"},
            %{"lib/shop/rounding.ex" => nil}
          ] do
        {skip, _tests} = affected(dir, store, edit)
        assert Enum.filter(skip, &String.starts_with?(&1, "Shop.Stock.")) == []
        for {path, _text} <- edit, do: File.write!(Path.join(dir, path), @files[path])
      end
    end
  end

  describe "testing/FR-1271/S2" do
    @describetag scenario: "testing/FR-1271/S2"

    @tag subject: "testing/FR-1271/S2/the-kit-changes"
    test "a change of the kit's source reruns every declaration's derived tests",
         %{tmp_dir: dir, store: store} do
      edit = %{"test_kit/shop/kit.ex" => @files["test_kit/shop/kit.ex"] <> "# touched\n"}
      {skip, tests} = affected(dir, store, edit)

      assert Enum.sort(tests) == [@suite, @sales]
      for name <- ~w(Stock.Item Stock.Move Sales.Order), do: assert(runs?(skip, "Shop." <> name))
    end
  end

  @tag subject: "testing/FR-1271/a-narrowed-file-records-no-pass"
  test "a file some of whose derived tests were left out records no pass", %{tmp_dir: dir} do
    store = Path.join(dir, "passes")
    File.mkdir_p!(store)
    file = Path.join(dir, @suite)

    recorded = fn skip, key ->
      run = Path.join(dir, "run.etf")

      File.write!(
        run,
        :erlang.term_to_binary(%{
          root: dir,
          store: store,
          misses: Path.join(dir, "misses"),
          mode: :module,
          keys: %{file => key},
          ranks: %{},
          derived_skip: skip
        })
      )

      {:ok, acc} = Recorder.init(run: run)

      [
        {:test_finished, finished(file, "Shop.Stock.Move", nil)},
        {:test_finished, finished(file, "Shop.Stock.Item", {:excluded, "derived"})},
        {:suite_finished, %{}}
      ]
      |> Enum.reduce(acc, fn event, acc ->
        {:noreply, acc} = Recorder.handle_cast(event, acc)
        acc
      end)

      Store.passed?(store, key)
    end

    refute recorded.(["Shop.Stock.Item"], "narrowed")
    assert recorded.([], "whole")
  end

  defp finished(file, declaration, state) do
    %ExUnit.Test{
      name: :"test #{declaration}",
      module: __MODULE__,
      state: state,
      time: 1,
      tags: %{file: file, derived: declaration}
    }
  end
end
