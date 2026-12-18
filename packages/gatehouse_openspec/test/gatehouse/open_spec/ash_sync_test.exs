defmodule Shop.SalesOrders.Order do
  @moduledoc false
  use Ash.Resource, domain: Shop.SalesOrders

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true, allow_nil?: false)
  end

  identities do
    identity(:unique_title, [:title], pre_check_with: Shop.SalesOrders)
  end

  actions do
    read :read do
      primary?(true)
      description("Lists the orders.")
    end

    create :place do
      accept([:title])
    end
  end
end

defmodule Shop.SalesOrders do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Shop.SalesOrders.Order)
  end
end

defmodule Gatehouse.OpenSpec.AshSyncTest do
  # protects: verification/FR-074, verification/FR-1069
  use ExUnit.Case, async: false
  # Sync: node_global -- the sync captures the node's standard error.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.AshSync

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @start "<!-- ash-derived:start domain=Shop.SalesOrders -->"
  @stop "<!-- ash-derived:end -->"

  defp seed(root, capability, body), do: put(root, "openspec/specs/#{capability}/spec.md", body)
  defp spec(root, cap), do: File.read!(Path.join(root, "openspec/specs/#{cap}/spec.md"))
  defp contract(root, cap), do: File.read!(Path.join(root, "openspec/specs/#{cap}/contract.md"))

  defp sync(root, opts \\ []) do
    check? = Keyword.get(opts, :check, false)

    capture_io(:stderr, fn ->
      out =
        capture_io(fn ->
          root |> AshSync.run([Shop.SalesOrders], opts) |> AshSync.report(check?)
        end)

      send(self(), {:out, out})
    end)

    receive do
      {:out, out} -> out
    end
  end

  defp fenced, do: "# sales-orders\n\nBEFORE\n\n#{@start}\nold\n#{@stop}\n\nAFTER\n"

  @tag scenario: "verification/FR-074/S1"
  test "sync moves the region to contract.md and leaves a pointer and no fence in spec.md",
       %{tmp_dir: root} do
    seed(root, "sales-orders", fenced())

    sync(root)

    contract = contract(root, "sales-orders")
    assert contract =~ @start
    assert contract =~ @stop
    assert contract =~ "### `Shop.SalesOrders.Order`"
    assert contract =~ "#### Identities"
    assert contract =~ "- **`place`** (`create`)"

    assert spec(root, "sales-orders") =~
             "BEFORE\n\nThe declared contract is in [`contract.md`](contract.md)"

    assert spec(root, "sales-orders") =~ "AFTER"
    refute spec(root, "sales-orders") =~ "ash-derived"
    assert sync(root) =~ "current  sales-orders"
  end

  @tag scenario: "verification/FR-074/S2"
  test "--check fails naming a spec.md that still holds a region", %{tmp_dir: root} do
    seed(root, "sales-orders", fenced())

    assert_raise Mix.Error, ~r{openspec/specs/sales-orders/spec\.md}, fn ->
      sync(root, check: true)
    end

    assert spec(root, "sales-orders") == fenced()
  end

  @tag scenario: "verification/FR-074/S3"
  test "--check fails naming contract.md when the DSL moved on", %{tmp_dir: root} do
    seed(root, "sales-orders", fenced())
    sync(root)
    put(root, "openspec/specs/sales-orders/contract.md", "#{@start}\nstale\n#{@stop}\n")

    assert_raise Mix.Error, ~r{openspec/specs/sales-orders/contract\.md}, fn ->
      sync(root, check: true)
    end
  end

  @tag scenario: "verification/FR-1069/S1"
  test "a domain's capability comes from its name in kebab case, or from the setting",
       %{tmp_dir: root} do
    seed(root, "sales-orders", fenced())
    seed(root, "sales", fenced())

    assert sync(root) =~ "synced   sales-orders"
    assert contract(root, "sales-orders") =~ "**Domain:** `Shop.SalesOrders`"
    refute File.exists?(Path.join(root, "openspec/specs/sales/contract.md"))

    config(root, ash_sync: [capabilities: %{Shop.SalesOrders => "sales"}])

    assert sync(root) =~ "synced   sales"
    assert contract(root, "sales") =~ "**Domain:** `Shop.SalesOrders`"
  end

  @tag scenario: "verification/FR-1069/S2"
  test "with no ceiling setting the undescribed count is printed and passes", %{tmp_dir: root} do
    seed(root, "sales-orders", fenced())
    sync(root)

    output = sync(root, check: true)

    assert output =~ "current  sales-orders"
    assert output =~ "1 undescribed (no ceiling set)"
  end

  test "a ceiling file holds the count: seeded by a plain run, failing --check when exceeded",
       %{tmp_dir: root} do
    config(root, ash_sync: [ceiling: "openspec/undescribed.ceiling"])
    seed(root, "sales-orders", fenced())

    assert sync(root) =~ "seeded   openspec/undescribed.ceiling at 1"
    assert sync(root, check: true) =~ "1 undescribed (ceiling 1)"

    put(root, "openspec/undescribed.ceiling", "# a comment\n0\n")

    assert_raise Mix.Error, ~r/over the ceiling/, fn -> sync(root, check: true) end
  end

  test "a capability with no spec, or a spec with no markers, is skipped", %{tmp_dir: root} do
    assert sync(root) =~ "skipped  sales-orders (not seeded)"

    seed(root, "sales-orders", "# sales-orders\n\nProse only.\n")
    assert sync(root) =~ "skipped  sales-orders (no derived markers)"
    assert spec(root, "sales-orders") == "# sales-orders\n\nProse only.\n"
  end

  test "--capability narrows the run", %{tmp_dir: root} do
    seed(root, "sales-orders", fenced())

    assert sync(root, capability: "other") =~ "undescribed"
    refute sync(root, capability: "other") =~ "sales-orders"
  end

  test "the project's own apps name the domains" do
    read = fn
      :gatehouse_openspec -> [Shop.SalesOrders]
      _ -> []
    end

    assert AshSync.project_domains(read) == [Shop.SalesOrders]
  end

  describe "the readonly step and a read-only contract.md" do
    @contract_path "openspec/specs/sales-orders/contract.md"

    defp held_repo!(root) do
      put(
        root,
        ".gatehouse.exs",
        inspect(extensions: [Gatehouse.OpenSpec], openspec: [], readonly: ["openspec/specs/**"])
      )

      seed(root, "sales-orders", fenced())
      sync(root)
      put(root, @contract_path, contract(root, "sales-orders") <> "\nHand-written note.\n")
      git_init(root)
      commit(root, "base")
      git(root, ~w(checkout -q -b work))
    end

    defp stale!(root) do
      text = contract(root, "sales-orders")
      put(root, @contract_path, String.replace(text, "Lists the orders.", "Lists them."))
      commit(root, "stale")
      git(root, ~w(branch -f main))
    end

    defp readonly(root) do
      Gatehouse.Config.with_scoped(:ash_domains, [Shop.SalesOrders], fn ->
        Gatehouse.Readonly.run(root, base: "main", actor: :agent)
      end)
    end

    @tag scenario: "verification/FR-9201/S1"
    test "a regenerated Ash section passes", %{tmp_dir: root} do
      held_repo!(root)
      stale!(root)

      sync(root)

      refute contract(root, "sales-orders") =~ "Lists them."
      assert readonly(root) == :ok
    end

    @tag scenario: "verification/FR-9201/S2"
    test "an edit to a line outside the generated section is refused", %{tmp_dir: root} do
      held_repo!(root)
      stale!(root)
      sync(root)

      put(
        root,
        @contract_path,
        String.replace(contract(root, "sales-orders"), "Hand-written note.", "A note.")
      )

      assert {:error, text} = readonly(root)
      assert text =~ "#{@contract_path}: modified"
    end

    @tag scenario: "verification/FR-9201/S3"
    test "a hand-edited Ash section that differs from the sync's output is refused",
         %{tmp_dir: root} do
      held_repo!(root)
      text = contract(root, "sales-orders")
      put(root, @contract_path, String.replace(text, "Lists the orders.", "Lists all orders."))

      assert {:error, found} = readonly(root)
      assert found =~ "#{@contract_path}: modified"
    end
  end
end
