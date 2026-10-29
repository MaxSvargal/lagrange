defmodule Mix.Tasks.OldNamesUpgradeTest do
  @moduledoc "`platform/FR-080`: a pin bump rewrites the product's old framework names."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  defp project do
    test_project(
      files: %{
        "services.env" => "# pins\nAXONN_POSTGRES_VERSION=18.6\nLAGRANGE_CADDY_VERSION=2.10\n",
        "ops/ansible/inventory/group_vars/all.yml" => """
        axonn_release_name: reelsberry
        axonn_slot_table: "{{ axonn_release_name }}_slots"
        reelsberry_web_root: apps/axonn_web
        """,
        "ops/host/product.env" => "AXONN_ROOT=/opt/reelsberry\nAXONN_DB_HOST=127.0.0.1\n",
        "ops/caddy/Caddyfile" => "on_demand_tls {\n  ask {$AXONN_ASK_ENDPOINT}\n}\n"
      }
    )
  end

  defp upgrade(igniter), do: Igniter.compose_task(igniter, "lagrange_kernel.upgrade", ~w(old new))

  defp content(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

  describe "platform/FR-080/S1" do
    @describetag scenario: "platform/FR-080/S1"

    @tag subject: "platform/FR-080/S1"
    test "one upgrade moves the product's copy" do
      igniter = upgrade(project())

      assert content(igniter, "services.env") =~ "\nLAGRANGE_POSTGRES_VERSION=18.6\n"

      assert content(igniter, "ops/ansible/inventory/group_vars/all.yml") == """
             lagrange_release_name: reelsberry
             lagrange_default_slot_table: "{{ lagrange_release_name }}_slots"
             reelsberry_web_root: apps/axonn_web
             """

      assert content(igniter, "ops/host/product.env") ==
               "LAGRANGE_ROOT=/opt/reelsberry\nAXONN_DB_HOST=127.0.0.1\n"

      assert content(igniter, "ops/caddy/Caddyfile") =~ "{$LAGRANGE_ASK_ENDPOINT}"
    end
  end

  describe "platform/FR-080/S2" do
    @describetag scenario: "platform/FR-080/S2"

    @tag subject: "platform/FR-080/S2"
    test "a second run changes nothing" do
      project()
      |> upgrade()
      |> apply_igniter!()
      |> upgrade()
      |> assert_unchanged()
    end
  end
end
