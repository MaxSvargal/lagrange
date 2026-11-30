# protects: coding-loop/FR-1923, the loop_host role sets no turn limit from the accounts and writes no
# per-account `turns` into the host profile, so the number of accounts never changes how many turns start
defmodule LagrangeHost.LoopHostTurnsTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")
  @render Path.join(LagrangeHost.priv(), "bin/render.sh")

  defp render(dir, claude) do
    dest = Path.join(dir, "loop_host.exs")

    vars = %{
      "lagrange_acct" => %{"name" => "dev1"},
      "lagrange_acct_uid" => 1000,
      "lagrange_acct_claude" => claude
    }

    {out, status} =
      System.cmd(
        @render,
        [
          Path.join(@loop_host, "templates/host_profile.exs.j2"),
          dest,
          "@" <> Path.join(@loop_host, "defaults/main.yml"),
          JSON.encode!(vars)
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    {terms, _} = Code.eval_file(dest)
    terms
  end

  describe "coding-loop/FR-1923/S1" do
    @describetag scenario: "coding-loop/FR-1923/S1"

    test "no task of the role sets the loop's turn limit from the accounts" do
      account = File.read!(Path.join(@loop_host, "tasks/account.yml"))

      refute File.exists?(Path.join(@loop_host, "tasks/turns.yml"))
      refute account =~ "turns.yml"
      refute account =~ "lagrange.loop limits"
      refute account =~ "'turns'"
    end

    test "a row naming turns renders a profile row without them", %{tmp_dir: dir} do
      rows = [
        %{"name" => "dev1", "user" => nil, "dir" => nil, "turns" => 10},
        %{"name" => "dev2", "user" => "dev2", "dir" => nil, "turns" => 20}
      ]

      accounts = render(dir, rows)[:accounts]

      assert accounts == [[name: "dev1"], [name: "dev2", user: "dev2"]]
      refute Enum.any?(accounts, &Keyword.has_key?(&1, :turns))
      assert render(dir, [])[:accounts] == nil
    end

    test "the role's defaults name no per-account turns" do
      defaults = File.read!(Path.join(@loop_host, "defaults/main.yml"))
      template = File.read!(Path.join(@loop_host, "templates/host_profile.exs.j2"))

      refute defaults =~ "`turns`"
      refute template =~ "turns"
      assert template =~ "accounts:"
      assert defaults =~ "lagrange_loop_claude_accounts: []"
    end
  end
end
