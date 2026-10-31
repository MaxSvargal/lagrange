defmodule Lagrange.Billing.SeedPlansTest do
  @moduledoc """
  `mix lagrange.billing.seed_plans`: the sample file seeds,
  no price list is assumed, and seeding twice leaves one row per plan with the file's latest values.
  """
  use Lagrange.Platform.DataCase, async: true

  # guards: billing/FR-004

  import LagrangeTestKit.Config

  alias Lagrange.Billing.Plan

  @sample Application.app_dir(:lagrange_billing, "priv/billing/plans.sample.yaml")

  defp plans, do: Plan |> Ash.Query.sort(:key) |> Ash.read!(authorize?: false)

  @tag subject: "Lagrange.Billing/shipped-file-seeds-second-run"
  test "the sample file seeds, and a second run adds no row" do
    assert {:ok, keys} = Lagrange.Billing.seed_plans(@sample)
    assert keys == ["free", "pro", "business", "enterprise"]
    first = plans()

    assert {:ok, ^keys} = Lagrange.Billing.seed_plans(@sample)
    assert length(plans()) == length(first)
    assert Enum.map(plans(), & &1.key) == Enum.sort(keys)
  end

  describe "with no path" do
    @tag subject: "Lagrange.Billing/unset-price-list-errors-naming-key"
    test "an unset price list is an error naming the key, and nothing is seeded" do
      without_config(:lagrange_billing, [:plans_path])

      assert {:error, message} = Lagrange.Billing.seed_plans()
      assert message =~ ":plans_path"
      assert message =~ "plans.sample.yaml"
      assert plans() == []
    end

    @tag subject: "Lagrange.Billing/app-relative-price-list-reads-from-app"
    test "an {app, relative} price list is read from that app" do
      with_config(:lagrange_billing,
        plans_path: {:lagrange_billing, "priv/billing/plans.sample.yaml"}
      )

      assert {:ok, ["free" | _]} = Lagrange.Billing.seed_plans()
    end

    @tag subject: "Lagrange.Billing/path-price-list-reads"
    test "a path price list is read" do
      with_config(:lagrange_billing, plans_path: @sample)

      assert {:ok, ["free" | _]} = Lagrange.Billing.seed_plans()
    end
  end

  @tag :tmp_dir
  @tag subject: "Lagrange.Billing/changed-allowance-updates-plan-place"
  test "a changed allowance updates the plan in place", %{tmp_dir: dir} do
    path = Path.join(dir, "plans.yaml")

    File.write!(
      path,
      "plans:\n  - {key: solo, tier: pro, included_tokens: 10, provider_refs: {}}\n"
    )

    assert {:ok, ["solo"]} = Lagrange.Billing.seed_plans(path)

    File.write!(
      path,
      "plans:\n  - {key: solo, tier: pro, included_tokens: 20, provider_refs: {}}\n"
    )

    assert {:ok, ["solo"]} = Lagrange.Billing.seed_plans(path)

    assert [%{key: "solo", included_tokens: 20}] = plans()
  end

  @tag :tmp_dir
  @tag subject: "Lagrange.Billing/file-without-plans-list-seeds"
  test "a file without a plans list seeds nothing", %{tmp_dir: dir} do
    path = Path.join(dir, "plans.yaml")
    File.write!(path, "tiers: []\n")
    assert {:error, _reason} = Lagrange.Billing.seed_plans(path)
    assert plans() == []
  end
end
