defmodule Lagrange.Billing.SeedPlansTest do
  @moduledoc """
  `mix lagrange.billing.seed_plans`: the shipped file seeds,
  and seeding twice leaves one row per plan with the file's latest values.
  """
  use Lagrange.Platform.DataCase, async: true

  # guards: billing/FR-004

  alias Lagrange.Billing.Plan

  defp plans, do: Plan |> Ash.Query.sort(:key) |> Ash.read!(authorize?: false)

  @tag subject: "Lagrange.Billing/shipped-file-seeds-second-run"
  test "the shipped file seeds, and a second run adds no row" do
    assert {:ok, keys} = Lagrange.Billing.seed_plans()
    assert keys == ["free", "pro", "business", "enterprise"]
    first = plans()

    assert {:ok, ^keys} = Lagrange.Billing.seed_plans()
    assert length(plans()) == length(first)
    assert Enum.map(plans(), & &1.key) == Enum.sort(keys)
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
