defmodule Gatehouse.Tests.LanesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Fixture
  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 300_000

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes do
      env = [{"MIX_ENV", "test"}]

      [
        {"one", "one", [], env},
        {"two", "two", [], env},
        {"two-serial", "two", ["--only", "serial"], env}
      ]
    end

    @impl true
    def split("one"), do: :partitioned
    def split("two-serial"), do: :serial
    def split(_name), do: :single

    @impl true
    def partitions, do: 2

    @impl true
    def named_lanes("first", _args), do: [hd(base_lanes())]

    @impl true
    def gate_lanes(_args), do: [{"gate", "", {:script, "./gate.sh"}, []}]
  end

  defmodule Budget do
    def at_once, do: 4
    def cases, do: 12
  end

  defmodule Tight do
    def at_once, do: 8
    def cases, do: 4
  end

  setup do
    root = Fixture.write!("lanes_project", "lanes")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root}
  end

  test "partitions the partitioned lanes, puts the serial ones first and splits them further" do
    names = Table |> Lanes.side_by_side_lanes([]) |> Enum.map(&elem(&1, 0))
    assert names == ~w(two-serial-1of3 two-serial-2of3 two-serial-3of3 one-1of2 one-2of2 two)

    assert [{"one", "one", ["--trace"], _}, {"two", "two", ["--trace"], _}] =
             Lanes.side_by_side_lanes(Table, ["--trace"])
  end

  test "the case budget is shared by the lanes that run at once, two cases each at least" do
    assert Lanes.max_cases(Budget) == 3
    assert Lanes.max_cases(Tight) == 2
  end

  @tag scenario: "testing/FR-902/S1"
  test "a single lane runs under the budget's --max-cases too" do
    lanes = Lanes.side_by_side_lanes(Table, [])
    assert {"two", "two", ["--max-cases", cases], _} = List.keyfind(lanes, "two", 0)
    assert cases == "#{Lanes.max_cases(Table)}"
  end

  @tag scenario: "testing/FR-901/S3"
  test "the pool admits a second unit only once memory has room for it" do
    {:ok, free} = Agent.start_link(fn -> 50 end)

    pool =
      Lanes.slot_pool(
        units: 3,
        free: fn -> Agent.get(free, & &1) end,
        reserve: 0,
        settle: 0,
        recheck: 20
      )

    send(pool, {:take, self(), 100})
    assert_receive :slot

    waiter =
      Task.async(fn ->
        send(pool, {:take, self(), 100})
        receive do: (:slot -> :admitted)
      end)

    refute Task.yield(waiter, 200)

    Agent.update(free, fn _ -> 200 end)
    assert Task.await(waiter) == :admitted
  end

  test "the pool never holds more than its units" do
    pool = Lanes.slot_pool(units: 1, free: fn -> nil end)
    send(pool, {:take, self(), 1})
    assert_receive :slot
    send(pool, {:take, spawn(fn -> receive do: (:never -> :ok) end), 1})
    send(pool, {:take, self(), 1})
    refute_receive :slot, 100
    send(pool, {:give, self()})
    refute_receive :slot, 100
  end

  test "a run outside the lanes holds a shared slot and gives it back" do
    held = for _ <- 1..(Lanes.at_once(Table) * 3), do: Lanes.with_slot(Table, fn -> :ran end)
    assert Enum.uniq(held) == [:ran]
  end

  test "a project that names no lane table runs its one suite at its root", %{root: root} do
    assert Lanes.table(root) == Lanes.OneSuite
    assert Lanes.OneSuite.base_lanes() == [{"test", "", [], []}]
  end

  test "--help and -h print usage and run nothing" do
    for flag <- ["--help", "-h"] do
      assert :ok = Lanes.main([flag], table: Table)
      assert_received {:mix_shell, :info, [usage]}
      assert usage =~ "mix test.lanes"
    end
  end

  test "--dry-run prints each lane with its env and runs nothing", %{root: root} do
    assert :ok = Lanes.main(["--dry-run", "--set", "first"], root: root, table: Table)
    assert_received {:mix_shell, :info, ["one: mix test in one MIX_ENV=test"]}
  end

  test "--gate --dry-run prints the gate lanes and runs none", %{root: root} do
    File.write!(Path.join(root, "gate.sh"), "#!/bin/sh\ntouch ran\n")
    File.chmod!(Path.join(root, "gate.sh"), 0o755)

    assert :ok = Lanes.affected(["--gate", "--dry-run"], root: root, table: Table)
    assert_received {:mix_shell, :info, ["gate: ./gate.sh in  "]}
    refute File.exists?(Path.join(root, "ran"))
  end

  test "runs two lanes side by side and reruns a failure alone", %{root: root} do
    lanes = [
      {"one", "one", [], [{"MIX_ENV", "test"}]},
      {"two", "two", [], [{"MIX_ENV", "test"}]}
    ]

    assert {:warned, _} = Lanes.run(lanes, nil, root: root, compile: false)

    assert_received {:mix_shell, :info, ["Running one, two side by side"]}
    assert_received {:mix_shell, :info, ["  two: rerunning 1 failed test(s) alone, " <> _]}

    assert_received {:mix_shell, :error,
                     ["  two: passes alone 3 times, failed under load: test/flaky_test.exs:" <> _]}

    assert_received {:mix_shell, :info, ["  one: Result: 1 passed"]}
  end

  defmodule PortTable do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: []

    @impl true
    def split(_name), do: :single

    @impl true
    def ports, do: ["LANE_PORT"]
  end

  test "a lane and its retry each bind a free port, not the one their env names", %{root: root} do
    {:ok, held} = :gen_tcp.listen(0, [])
    {:ok, taken} = :inet.port(held)
    File.mkdir_p!(Path.join(root, "bind/test"))

    File.write!(Path.join(root, "bind/mix.exs"), """
    defmodule Bind.MixProject do
      use Mix.Project

      def project, do: [app: :bind, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(root, "bind/test/test_helper.exs"), "ExUnit.start()\n")

    File.write!(Path.join(root, "bind/test/bind_test.exs"), """
    defmodule Bind.BindTest do
      use ExUnit.Case, async: true

      test "binds its port, then fails on its first run only" do
        port = String.to_integer(System.fetch_env!("LANE_PORT"))
        assert {:ok, socket} = :gen_tcp.listen(port, [])
        :gen_tcp.close(socket)
        marker = Path.expand("../bind.marker", __DIR__)
        first? = not File.exists?(marker)
        File.write!(marker, "")
        refute first?
      end
    end
    """)

    lanes = [{"bind", "bind", [], [{"MIX_ENV", "test"}, {"LANE_PORT", "#{taken}"}]}]

    assert {:warned, _} = Lanes.run(lanes, nil, root: root, compile: false, table: PortTable)

    assert_received {:mix_shell, :error,
                     ["  bind: passes alone 3 times, failed under load: " <> _]}

    :gen_tcp.close(held)
  end

  test "a retry keeps the lane's tag filters and selects only the failures" do
    args = ["--exclude", "model_live", "--include", "integration_cli", "--max-cases", "2"]

    assert Lanes.retry_commands(args, ["test/a_test.exs:4", "test/a_test.exs:9"], [
             "test/b_test.exs"
           ]) ==
             [
               ["test", "--exclude", "model_live", "--include", "integration_cli"] ++
                 ["--only", "location:test/a_test.exs:4", "--only", "location:test/a_test.exs:9"] ++
                 ["test/a_test.exs"],
               [
                 "test",
                 "--exclude",
                 "model_live",
                 "--include",
                 "integration_cli",
                 "test/b_test.exs"
               ]
             ]
  end

  test "a retry runs none of the tests the lane excluded", %{root: root} do
    File.mkdir_p!(Path.join(root, "tiers/test"))

    File.write!(Path.join(root, "tiers/mix.exs"), """
    defmodule Tiers.MixProject do
      use Mix.Project

      def project, do: [app: :tiers, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(
      Path.join(root, "tiers/test/test_helper.exs"),
      "ExUnit.start(exclude: [:model_live])\n"
    )

    first_run = """
      defp first_run?(name) do
        marker = Path.join(System.tmp_dir!(), "\#{name}.marker")
        first? = not File.exists?(marker)
        File.write!(marker, "")
        first?
      end
    """

    File.write!(Path.join(root, "tiers/test/line_test.exs"), """
    defmodule Tiers.LineTest do
      use ExUnit.Case, async: true

      test "fails on its first run only", do: refute(first_run?("line"))

      @tag :model_live
      test "excluded", do: flunk("ran an excluded test")

    #{first_run}
    end
    """)

    File.write!(Path.join(root, "tiers/test/setup_all_test.exs"), """
    defmodule Tiers.SetupAllTest do
      use ExUnit.Case, async: true

      setup_all do
        if first_run?("setup_all"), do: raise("first run"), else: :ok
      end

      test "passes once its setup_all does", do: :ok

      @tag :model_live
      test "excluded", do: flunk("ran an excluded test")

    #{first_run}
    end
    """)

    {_, 0} = System.cmd("git", ["add", "tiers"], cd: root)
    lanes = [{"tiers", "tiers", ["--exclude", "integration_cli"], [{"MIX_ENV", "test"}]}]

    assert {:warned, _} = Lanes.run(lanes, nil, root: root, compile: false)
    assert_received {:mix_shell, :info, ["  tiers: rerunning 2 failed test(s) alone, " <> _]}

    assert_received {:mix_shell, :error,
                     [
                       "  tiers: passes alone 3 times, failed under load: test/line_test.exs:" <>
                         _
                     ]}

    assert_received {:mix_shell, :error,
                     ["  tiers: passes alone 3 times, failed under load: test/setup_all_test.exs"]}
  end

  test "a setup_all module no test file defines leaves the lane failed, unretried", %{
    root: root
  } do
    File.mkdir_p!(Path.join(root, "nameless/test"))

    File.write!(Path.join(root, "nameless/mix.exs"), """
    defmodule Nameless.MixProject do
      use Mix.Project

      def project, do: [app: :nameless, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(root, "nameless/test/test_helper.exs"), "ExUnit.start()\n")

    File.write!(Path.join(root, "nameless/test/nameless_test.exs"), """
    Module.create(
      Nameless.HiddenTest,
      quote do
        use ExUnit.Case
        setup_all do: raise("always")
        test "never runs", do: :ok
      end,
      __ENV__
    )
    """)

    {_, 0} = System.cmd("git", ["add", "nameless"], cd: root)
    lanes = [{"nameless", "nameless", [], [{"MIX_ENV", "test"}]}]

    assert_raise Mix.Error, ~r/the suite failed in: nameless/, fn ->
      Lanes.run(lanes, nil, root: root, compile: false)
    end

    refute_received {:mix_shell, :info, ["  nameless: rerunning " <> _]}
    refute_received {:mix_shell, :error, ["  nameless: passes alone " <> _]}
  end

  describe "the watch" do
    defp script(root, name, body) do
      File.write!(Path.join(root, name), "#!/bin/sh\n" <> body)
      File.chmod!(Path.join(root, name), 0o755)
      [{name, "", {:script, "./" <> name}, []}]
    end

    @tag scenario: "testing/FR-905/S1"
    test "a lane that writes into the checkout fails naming the path", %{root: root} do
      lanes = script(root, "stray.sh", "touch stray.txt\n")

      assert_raise Mix.Error, ~r/stray\.txt: a test wrote it into the checkout/, fn ->
        Lanes.run(lanes, nil, root: root, compile: false)
      end
    end

    test "a collections cache a lane installs is build output, not a stray", %{root: root} do
      lanes =
        script(
          root,
          "collections.sh",
          "mkdir -p .collections && touch .collections/a\n"
        )

      assert :ok = Lanes.run(lanes, nil, root: root, compile: false)
    end

    @tag subject: "Gatehouse.Tests.Lanes/share-build-lock"
    test "a lane's own TMPDIR holds Mix's build-lock directory as a link to the gate's",
         %{root: root} do
      name = "mix_lock_user#{Mix.Utils.detect_user_id!()}"
      lanes = script(root, "lock.sh", "test -L \"${TMPDIR%/}/#{name}\"\n")

      assert :ok = Lanes.run(lanes, nil, root: root, compile: false)
    end

    @tag scenario: "testing/FR-905/S2"
    test "a link back into the checkout fails the run, and an older one is removed", %{root: root} do
      File.mkdir_p!(Path.join(root, "tmp"))
      File.ln_s!(root, Path.join(root, "tmp/old"))
      File.mkdir_p!(Path.join(root, "priv"))
      lanes = script(root, "link.sh", "ln -s \"$PWD\" tmp/loop\nln -s \"$PWD/priv\" tmp/leaf\n")

      error =
        assert_raise Mix.Error, ~r{tmp/loop: links back into the checkout}, fn ->
          Lanes.run(lanes, nil, root: root, compile: false)
        end

      refute error.message =~ "tmp/leaf"

      assert_received {:mix_shell, :info, ["  removed a link back into the checkout" <> _]}
      refute File.exists?(Path.join(root, "tmp/old"))
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a lane runs its suite with no actor, whatever env it is handed",
         %{root: root, tmp_dir: tmp} do
      out = Path.join(tmp, "actor")

      [{name, dir, command, _}] =
        script(root, "actor.sh", "printf %s \"${GATEHOUSE_ACTOR-unset}\" > \"#{out}\"\n")

      assert :ok =
               Lanes.run([{name, dir, command, [{"GATEHOUSE_ACTOR", "agent"}]}], nil,
                 root: root,
                 compile: false
               )

      assert File.read!(out) == "unset"
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a lane runs its suite with no base, whatever env it is handed",
         %{root: root, tmp_dir: tmp} do
      out = Path.join(tmp, "base")

      [{name, dir, command, _}] =
        script(root, "base.sh", "printf %s \"${GATEHOUSE_BASE-unset}\" > \"#{out}\"\n")

      assert :ok =
               Lanes.run([{name, dir, command, [{"GATEHOUSE_BASE", "server/main"}]}], nil,
                 root: root,
                 compile: false
               )

      assert File.read!(out) == "unset"
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a lane runs its suite stopping at its first red, whatever env it is handed",
         %{root: root, tmp_dir: tmp} do
      out = Path.join(tmp, "keep_going")

      [{name, dir, command, _}] =
        script(root, "keep.sh", "printf %s \"${GATEHOUSE_KEEP_GOING-unset}\" > \"#{out}\"\n")

      assert :ok =
               Lanes.run([{name, dir, command, [{"GATEHOUSE_KEEP_GOING", "1"}]}], nil,
                 root: root,
                 compile: false
               )

      assert File.read!(out) == "0"
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a lane's Python writes no bytecode beside the checkout's sources",
         %{root: root, tmp_dir: tmp} do
      out = Path.join(tmp, "bytecode")

      [{name, dir, command, _}] =
        script(
          root,
          "bytecode.sh",
          "printf %s \"${PYTHONDONTWRITEBYTECODE-unset}\" > \"#{out}\"\n"
        )

      assert :ok = Lanes.run([{name, dir, command, []}], nil, root: root, compile: false)

      assert File.read!(out) == "1"
    end

    test "a lane's TMPDIR leaves room for a Unix socket a tool makes under it", %{root: root} do
      out = Path.join(System.tmp_dir!(), "lane-tmpdir-#{System.unique_integer([:positive])}")
      lanes = script(root, "tmpdir.sh", "printf %s \"$TMPDIR\" > \"#{out}\"\n")

      assert :ok = Lanes.run(lanes, nil, root: root, compile: false)

      socket = Path.join([File.read!(out), "pymp-abcdefgh", "listener-abcdefgh"])
      File.rm!(out)
      assert byte_size(socket) < 104
    end

    @tag scenario: "testing/FR-904/S1"
    test "a lane over its RSS cap is killed and named with its peak and the cap", %{root: root} do
      lanes = script(root, "big.sh", "exec perl -e '$x = \"a\" x 300_000_000; sleep 30'\n")

      assert_raise Mix.Error, ~r/big\.sh: killed at \d+ MB RSS, over its cap of 100 MB/, fn ->
        Lanes.run(lanes, nil, root: root, compile: false, rss_cap: 100 * 1024 * 1024)
      end
    end

    @tag scenario: "testing/FR-1615/S1"
    test "a lane killed over its cap whose environment rerun passes leaves the run green", %{
      root: root
    } do
      marker = Path.join(System.tmp_dir!(), "lane-cap-once-#{System.unique_integer([:positive])}")

      lanes =
        script(
          root,
          "once.sh",
          "if [ -e \"#{marker}\" ]; then echo \"1 test, 0 failures\"; exit 0; fi\n" <>
            "touch \"#{marker}\"\nexec perl -e '$x = \"a\" x 300_000_000; sleep 30'\n"
        )

      try do
        assert :ok = Lanes.run(lanes, nil, root: root, compile: false, rss_cap: 100 * 1024 * 1024)
      after
        File.rm(marker)
      end
    end
  end
end
