defmodule Lagrange.Loop.ProductBuildTest do
  # protects: coding-loop/FR-1962 the watch builds its checkout once per tree
  # before it reads state, and on a red build alerts and holds: until the
  # tree moves on a compiler error, for one tick on a build that did not finish.
  use Lagrange.Loop.Case, async: false, reason: "captures the standard error of the whole VM"

  alias Lagrange.Loop.{Inbox, ProductBuild}

  defp counting(result) do
    test = self()

    fn args, dir ->
      send(test, {:built, args, dir})
      result
    end
  end

  @tag scenario: "coding-loop/FR-1962/S2"
  test "a green tree builds once and ticks", %{dir: dir} do
    root = repo!(dir, %{})

    assert ProductBuild.ensure(root, cmd: counting({"", 0})) == :ok
    assert_received {:built, ["compile"], ^root}
    assert ProductBuild.ensure(root, cmd: counting({"", 0})) == :ok
    refute_received {:built, _, _}
  end

  @tag scenario: "coding-loop/FR-1962/S2"
  test "a red build alerts with its last error line and holds until the tree moves", %{dir: dir} do
    root = repo!(dir, %{})
    out = "Compiling 3 files (.ex)\n** (CompileError) lib/a.ex:1: undefined function x/0\nmore\n"

    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      assert ProductBuild.ensure(root, cmd: counting({out, 1})) == :held
      assert ProductBuild.ensure(root, cmd: counting({out, 1})) == :held
    end)

    assert_received {:built, _, _}
    refute_received {:built, _, _}
    assert [item] = for(i <- Inbox.items(root), i.kind == "build", do: i)
    assert item.reason =~ "exited 1: ** (CompileError) lib/a.ex:1: undefined function x/0"

    write!(root, "lib/a.ex", "fixed")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "fix"])

    assert ProductBuild.ensure(root, cmd: counting({"", 0})) == :ok
    assert for(i <- Inbox.items(root), i.kind == "build", do: i) == []
  end

  @tag scenario: "coding-loop/FR-1962/S2"
  test "each tick held on a compiler error logs that it waits for the tree", %{dir: dir} do
    root = repo!(dir, %{})
    out = "== Compilation error in file lib/a.ex ==\n** (CompileError) lib/a.ex:1\n"

    log =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        ProductBuild.ensure(root, cmd: counting({out, 1}))
        ProductBuild.ensure(root, cmd: counting({out, 1}))
      end)

    assert [_, _] = String.split(log, "\n", trim: true)
    assert log =~ "builds again when the tree moves"
    assert_received {:built, _, _}
    refute_received {:built, _, _}
  end

  # Answers each build with the next of `results`, the last one for good.
  defp sequence(results) do
    test = self()
    {:ok, agent} = Agent.start_link(fn -> results end)

    fn args, dir ->
      send(test, {:built, args, dir})
      Agent.get_and_update(agent, fn [r | rest] -> {r, if(rest == [], do: [r], else: rest)} end)
    end
  end

  @tag scenario: "coding-loop/FR-1962/S2"
  test "a tick held on a tree its base has moved past moves the checkout and builds again",
       %{dir: dir} do
    root = repo!(dir, %{})
    remote = Path.join(dir, "remote.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", remote])
    git!(root, ["remote", "add", "origin", remote])
    git!(root, ["push", "-q", "-u", "origin", "main"])
    git!(dir, ["clone", "-q", remote, "other"])
    other = Path.join(dir, "other")
    write!(other, "lib/a.ex", "fixed")
    git!(other, ["add", "-A"])

    git!(other, [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.com",
      "commit",
      "-q",
      "-m",
      "fix"
    ])

    git!(other, ["push", "-q", "origin", "main"])
    out = "== Compilation error in file lib/a.ex ==\n** (CompileError) lib/a.ex:1\n"
    cmd = sequence([{out, 1}, {"", 0}])

    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      assert ProductBuild.ensure(root, cmd: cmd, base: "main") == :held
    end)

    assert ProductBuild.ensure(root, cmd: cmd, base: "main") == :ok
    assert File.read!(Path.join(root, "lib/a.ex")) == "fixed"
    assert_received {:built, _, _}
    assert_received {:built, _, _}
  end

  @dep "** (File.Error) could not read file \"deps/yamerl/include/yamerl_constr.hrl\": no such file or directory\ncould not compile dependency :yaml_elixir, \"mix compile\" failed\n"

  defp dangling!(root, links) do
    build = Path.join(root, "_build")

    for {app, name, target} <- links do
      File.mkdir_p!(Path.join(build, "dev/lib/#{app}"))
      File.ln_s!(target, Path.join(build, "dev/lib/#{app}/#{name}"))
    end

    build
  end

  @tag scenario: "coding-loop/FR-1962/S3"
  test "a dependency error beside dangling build links relinks them and builds once more",
       %{dir: dir} do
    root = repo!(dir, %{})
    write!(root, "deps/yamerl/include/yamerl_constr.hrl", "hrl")
    build = dangling!(root, [{"yamerl", "include", "../../../../../loops/x/deps/yamerl/include"}])
    cmd = sequence([{@dep, 1}, {"", 0}])

    assert ProductBuild.ensure(root, cmd: cmd) == :ok
    assert File.read!(Path.join(build, "dev/lib/yamerl/include/yamerl_constr.hrl")) == "hrl"
    assert_received {:built, _, _}
    assert_received {:built, _, _}
  end

  @tag scenario: "coding-loop/FR-1962/S3"
  test "a dangling build link with nothing to point at is named with its dep in the alert",
       %{dir: dir} do
    root = repo!(dir, %{})
    build = dangling!(root, [{"purl", "priv", "../../../../../loops/x/deps/purl/priv"}])
    link = Path.join(build, "dev/lib/purl/priv")

    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      assert ProductBuild.ensure(root, cmd: counting({@dep, 1})) == :held
    end)

    assert_received {:built, _, _}
    refute_received {:built, _, _}
    assert [item] = for(i <- Inbox.items(root), i.kind == "build", do: i)
    assert item.reason =~ "dangling links in the build root: purl #{link}"
  end

  @tag scenario: "coding-loop/FR-1962/S3"
  test "the product builds in its own build root, never the runtime's of MIX_BUILD_ROOT",
       %{dir: dir} do
    root = repo!(dir, %{})
    write!(root, "deps/yamerl/include/yamerl_constr.hrl", "hrl")
    target = "../../../../../loops/x/deps/yamerl/include"
    dangling!(root, [{"yamerl", "include", target}])
    runtime = Path.join(dir, "share/resher-c0faa90e6a.build")
    File.mkdir_p!(Path.join(runtime, "dev/lib/yamerl"))
    File.ln_s!(target, Path.join(runtime, "dev/lib/yamerl/include"))
    cmd = sequence([{@dep, 1}, {"", 0}])

    System.put_env("MIX_BUILD_ROOT", runtime)

    try do
      assert ProductBuild.ensure(root, cmd: cmd) == :ok
    after
      System.delete_env("MIX_BUILD_ROOT")
    end

    assert File.read!(Path.join(root, "_build/dev/lib/yamerl/include/yamerl_constr.hrl")) == "hrl"
    assert {:ok, ^target} = File.read_link(Path.join(runtime, "dev/lib/yamerl/include"))
  end

  # Recorded on 178 on 2026-12-20, the watch of RESHER at tree 115b46c743f8.
  @stale """
  Compiling 412 files (.ex)
  == Compilation error in file lib/resher/billing/invoice.ex ==
  ** (UndefinedFunctionError) function AshMoney.Types.Money.constraints_schema/0 is undefined or private, but the behaviour Ash.Type expects it to be present.
  """

  defp stale!(root) do
    for {app, mod} <- [
          {"ash", "Ash.Type"},
          {"ash_money", "AshMoney.Types.Money"},
          {"resher", "Resher.Billing"}
        ] do
      write!(root, "_build/dev/lib/#{app}/ebin/Elixir.#{mod}.beam", "beam")
    end

    for app <- ~w(ash ash_money ash_postgres ashes spark),
        do: File.mkdir_p!(Path.join(root, "deps/#{app}"))
  end

  @tag scenario: "coding-loop/FR-1962/S3"
  test "a compiler error in a dependency's module force-compiles its family once and builds again",
       %{dir: dir} do
    root = repo!(dir, %{})
    stale!(root)
    cmd = sequence([{@stale, 1}, {"", 0}, {"", 0}])

    log =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        assert ProductBuild.ensure(root, cmd: cmd) == :ok
      end)

    assert_received {:built, ["compile"], _}
    assert_received {:built, ["deps.compile", "ash", "ash_money", "ash_postgres", "--force"], _}
    assert_received {:built, ["compile"], _}
    assert log =~ "stale dependency ash, ash_money"
    assert for(i <- Inbox.items(root), i.kind == "build", do: i) == []
  end

  @tag scenario: "coding-loop/FR-1962/S3"
  test "a dependency still red after its forced compile alerts naming it and the fix taken",
       %{dir: dir} do
    root = repo!(dir, %{})
    stale!(root)
    cmd = sequence([{@stale, 1}, {"", 0}, {@stale, 1}])

    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      assert ProductBuild.ensure(root, cmd: cmd) == :held
    end)

    assert [item] = for(i <- Inbox.items(root), i.kind == "build", do: i)

    assert item.reason =~
             "but the behaviour Ash.Type expects it to be present.; stale dependency ash, ash_money: " <>
               "ran mix deps.compile ash ash_money ash_postgres --force"
  end

  @tag scenario: "coding-loop/FR-1962/S3"
  test "a held tree builds again when the build root's dependencies change", %{dir: dir} do
    root = repo!(dir, %{})
    out = "== Compilation error in file lib/a.ex ==\n** (CompileError) lib/a.ex:1\n"
    manifest = Path.join(root, "_build/dev/lib/ash/.mix/compile.elixir")
    write!(root, "_build/dev/lib/ash/.mix/compile.elixir", "old")
    File.touch!(manifest, System.os_time(:second) - 60)

    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      assert ProductBuild.ensure(root, cmd: counting({out, 1})) == :held
      assert ProductBuild.ensure(root, cmd: counting({out, 1})) == :held
    end)

    assert_received {:built, _, _}
    refute_received {:built, _, _}

    File.touch!(manifest, System.os_time(:second) + 60)
    assert ProductBuild.ensure(root, cmd: counting({"", 0})) == :ok
    assert_received {:built, _, _}
  end

  @wall "lane-gate: seat 2 of resher ran over its wall time of 3600 s; stopped"

  @unfinished [
    {"wall time", "lagrange-mix: compile on seat 2\n#{@wall}\n", 124, @wall},
    {"wall time after a compiler line", "== Compilation error in file lib/a.ex ==\n#{@wall}\n",
     124, @wall},
    {"no free seat", "lane-gate: no free seat of resher\n", 75, "no free seat"},
    {"prerequisites", "error: 6f0f7675b: Repository lacks these prerequisite commits\n", 1,
     "lacks these prerequisite commits"},
    {"ssh", "ssh: connect to host 178 port 22: Connection refused\n", 255, "Connection refused"},
    {"silent exit", "lagrange-mix: forwarding\n", 1, "lagrange-mix: forwarding"}
  ]

  for {name, out, status, line} <- @unfinished do
    @tag scenario: "coding-loop/FR-1962/S3"
    test "a #{name} build is built again at the next tick", %{dir: dir} do
      root = repo!(dir, %{})
      cmd = counting({unquote(out), unquote(status)})

      log =
        ExUnit.CaptureIO.capture_io(:stderr, fn ->
          assert ProductBuild.ensure(root, cmd: cmd) == :held
          assert ProductBuild.ensure(root, cmd: cmd) == :held
        end)

      assert_received {:built, _, _}
      assert_received {:built, _, _}
      assert [first, second] = String.split(log, "\n", trim: true)
      assert first =~ "builds again at the next tick"
      assert second =~ "builds again at the next tick"
      assert [item] = for(i <- Inbox.items(root), i.kind == "build", do: i)
      assert item.reason =~ unquote(line)

      assert ProductBuild.ensure(root, cmd: counting({"", 0})) == :ok
      assert for(i <- Inbox.items(root), i.kind == "build", do: i) == []
    end
  end
end
