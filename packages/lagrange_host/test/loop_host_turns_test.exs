# protects: every converge sets the loop's turn limit to the sum of `turns` over lagrange_loop_claude_accounts, so a lost or empty loop database gets it back, and a converge that finds it set changes nothing (deployment/FR-375)
defmodule LagrangeHost.LoopHostTurnsTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, write_bins: 2]

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # `mix lagrange.loop limits` over a database that is one file: absent is an empty database.
  @bins %{
    "lagrange-as" => ~S"""
    #!/bin/sh
    shift 2
    exec "$@"
    """,
    "mix" => ~S"""
    #!/bin/sh
    echo "mix $* in $(pwd)" >> "$STUB_LOG"
    [ "$1 $2" = "lagrange.loop limits" ] || exit 0
    [ -z "$STUB_DB_DOWN" ] || { echo "database unreachable" >&2; exit 1; }
    if [ "$3" = --turns ]; then echo "$4" > "$STUB_DB"; fi
    if [ -s "$STUB_DB" ]; then echo "turns: $(cat "$STUB_DB")"; else echo "turns: 11 (default: the smaller of the cores and the memory runs may hold over run_memory)"; fi
    """
  }

  @accounts [
    %{"name" => "dev1", "turns" => 16},
    %{"name" => "dev2", "turns" => 16},
    %{"name" => "dev3"}
  ]

  defp converge(dir, accounts, opts \\ []) do
    bin = write_bins(dir, @bins)
    home = Path.join(dir, "homes/dev1")
    File.mkdir_p!(Path.join(home, "loops/demo"))

    play(
      dir,
      %{
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop"}],
        "lagrange_loop_claude_accounts" => accounts,
        "lagrange_acct" => %{"name" => "dev1"},
        "lagrange_acct_home" => home
      },
      ["turns.yml"],
      [
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_DB", Path.join(dir, "db")},
        {"STUB_DB_DOWN", if(opts[:db_down], do: "1", else: "")}
      ]
    )
  end

  defp db(dir), do: File.read(Path.join(dir, "db"))

  describe "deployment/FR-375/S1" do
    @describetag scenario: "deployment/FR-375/S1"

    test "a converge on an empty loop database leaves turns at the sum of the accounts' turns, and a second changes nothing",
         %{tmp_dir: dir} do
      {out, 0} = converge(dir, @accounts)

      assert db(dir) == {:ok, "32\n"}, out
      assert out =~ ~r/changed=1/, out

      assert File.read!(Path.join(dir, "log")) =~
               "mix lagrange.loop limits --turns 32 in #{dir}/homes/dev1/loops/demo"

      {again, 0} = converge(dir, @accounts)

      assert again =~ ~r/changed=0/, again
      assert db(dir) == {:ok, "32\n"}
    end

    test "every converge of the owner's account sets the limit, after the checkouts' setup" do
      account = File.read!(Path.join(LagrangeHost.package_roles(), "loop_host/tasks/account.yml"))
      {repos, _} = :binary.match(account, "include_tasks: repo.yml")
      {turns, _} = :binary.match(account, "import_tasks: turns.yml")

      assert repos < turns

      refute account
             |> binary_part(turns, byte_size(account) - turns)
             |> String.contains?("when:")
    end

    test "a limit set by hand to another number is put back to the sum", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "db"), "11\n")
      {out, 0} = converge(dir, @accounts)

      assert db(dir) == {:ok, "32\n"}, out
    end
  end

  describe "deployment/FR-375/S2" do
    @describetag scenario: "deployment/FR-375/S2"

    test "with no row naming turns the limit is left as it is", %{tmp_dir: dir} do
      {out, 0} = converge(dir, [%{"name" => "dev1"}])

      assert db(dir) == {:error, :enoent}, out
      refute File.exists?(Path.join(dir, "log")) and File.read!(Path.join(dir, "log")) =~ "limits"
    end

    test "a database that cannot be reached is named in a warning and the converge goes on",
         %{tmp_dir: dir} do
      {out, 0} = converge(dir, @accounts, db_down: true)

      assert out =~ "warning: the turn limit of dev1 is not set to 32", out
      assert out =~ "database unreachable", out
    end
  end
end
