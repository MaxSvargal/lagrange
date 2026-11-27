defmodule LagrangeHost.LoopHostTurnOwnerTest do
  @moduledoc "`deployment/FR-1520`: a loop's turns run as the worktree's owner unless a row asks for its user."
  use ExUnit.Case, async: true

  @role Path.join(LagrangeHost.package_roles(), "loop_host")

  describe "turns run as the worktree's owner (deployment/FR-1520)" do
    @tag scenario: "deployment/FR-1520/S1"
    test "a row naming another user runs as that user only with as_user" do
      defaults = YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))
      assert defaults["lagrange_loop_turn_users"] =~ "as_user"

      [rows] =
        for t <- YamlElixir.read_from_file!(Path.join(@role, "tasks/account.yml")),
            facts = t["ansible.builtin.set_fact"],
            is_map(facts) and Map.has_key?(facts, "lagrange_acct_claude") and t["loop"],
            do: t

      assert rows["vars"]["lagrange_acct_other"] =~ "lagrange_loop_turn_users"
    end
  end
end
