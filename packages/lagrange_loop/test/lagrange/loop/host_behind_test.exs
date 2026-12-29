# protects: coding-loop/FR-592 a host whose converged marker lags its source ref by a commit older than converge_hours keeps one host_behind item naming both commits, the count, the roles and the converge command, counts an old marker from its file time, and closes once a converge reaches the source
defmodule Lagrange.Loop.HostBehindTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Config, Inbox, Silences}

  @roles "packages/lagrange_host/priv/ansible/roles"
  @now ~U[2026-11-27 12:00:00Z]

  setup %{dir: dir} do
    root =
      repo!(dir, %{"c" => planned()},
        config:
          "[on_wait: \"cat >> #{dir}/on_wait.log; echo >> #{dir}/on_wait.log\", " <>
            "health: [converge_hours: 24]]"
      )

    work = Path.join(dir, "work")
    source = Path.join(dir, "srv/lagrange.git")
    File.mkdir_p!(work)
    run!(work, ~w(init -q --initial-branch=main))

    {:ok,
     root: root,
     config: Config.load(root),
     work: work,
     source: source,
     marker: Path.join(dir, "host-converged")}
  end

  defp run!(dir, args, env \\ []) do
    {out, 0} =
      System.cmd("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@t" | args],
        env: env,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  # A commit of `path` dated `at`; the source is a bare clone pushed after.
  defp commit!(ctx, path, at) do
    file = Path.join(ctx.work, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, "#{System.unique_integer()}\n")
    stamp = DateTime.to_iso8601(at)
    env = [{"GIT_AUTHOR_DATE", stamp}, {"GIT_COMMITTER_DATE", stamp}]
    run!(ctx.work, ["add", path], env)
    run!(ctx.work, ["commit", "-q", "-m", path], env)
    run!(ctx.work, ~w(rev-parse HEAD))
  end

  defp publish!(ctx) do
    unless File.dir?(ctx.source), do: run!(ctx.work, ~w(init -q --bare #{ctx.source}))
    run!(ctx.work, ["push", "-q", "-f", ctx.source, "main"])
  end

  defp marker!(ctx, commit, at) do
    lines =
      ["loop_host"] ++
        if(commit, do: ["commit: #{commit}"], else: []) ++
        ["source: #{ctx.source} main", "at: #{DateTime.to_iso8601(at)}"]

    File.write!(ctx.marker, Enum.join(lines, "\n") <> "\n")
  end

  defp host_check(ctx, now \\ @now) do
    Silences.host_behind(ctx.root, %{now: now}, ctx.config, marker: ctx.marker)
  end

  defp items(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "host_behind"))

  defp notified(dir) do
    case File.read(Path.join(dir, "on_wait.log")) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.map(&JSON.decode!/1)
        |> Enum.filter(&(&1["kind"] == "host_behind"))

      _ ->
        []
    end
  end

  defp days(n), do: DateTime.add(@now, -n * 86_400, :second)
  defp hours(n), do: DateTime.add(@now, -n * 3600, :second)

  @tag scenario: "coding-loop/FR-592/S1"
  test "a host eight days behind opens one item", ctx do
    a = commit!(ctx, "README", days(9))
    marker!(ctx, a, days(8))

    for n <- 1..40 do
      path = if n <= 3, do: "#{@roles}/loop_host/tasks/t#{n}.yml", else: "lib/f#{n}.ex"
      commit!(ctx, path, DateTime.add(days(8), n * 60, :second))
    end

    b = run!(ctx.work, ~w(rev-parse HEAD))
    publish!(ctx)

    assert host_check(ctx) == :behind
    assert [item] = items(ctx.root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ String.slice(a, 0, 12)
    assert item.reason =~ String.slice(b, 0, 12)
    assert item.reason =~ "40 commits"
    assert item.reason =~ "loop_host"
    assert item.reason =~ "mix host.converge"
    assert [_] = notified(ctx.dir)

    host_check(ctx)
    assert [again] = items(ctx.root)
    assert {again.id, again.seen} == {item.id, 2}
    assert [_] = notified(ctx.dir)
  end

  @tag scenario: "coding-loop/FR-592/S2"
  test "a fresh lag opens nothing, counted from the oldest missing commit", ctx do
    a = commit!(ctx, "README", days(30))
    marker!(ctx, a, days(30))
    commit!(ctx, "lib/b.ex", hours(2))
    publish!(ctx)

    assert host_check(ctx) == :current
    assert items(ctx.root) == []
  end

  @tag scenario: "coding-loop/FR-592/S3"
  test "an old marker counts from its file time", ctx do
    commit!(ctx, "README", days(9))
    publish!(ctx)
    File.write!(ctx.marker, "loop_host\n")
    File.touch!(ctx.marker, DateTime.to_unix(days(8)))

    assert Silences.host_behind(ctx.root, %{now: @now}, ctx.config,
             marker: ctx.marker,
             source: {ctx.source, "main"}
           ) == :behind

    assert [item] = items(ctx.root)
    assert item.reason =~ "unknown commit"
  end

  @tag scenario: "coding-loop/FR-592/S4"
  test "a converge to the source or past it closes the item", ctx do
    a = commit!(ctx, "README", days(9))
    marker!(ctx, a, days(8))
    b = commit!(ctx, "lib/b.ex", days(8))
    publish!(ctx)

    assert host_check(ctx) == :behind
    assert [_] = items(ctx.root)

    c = commit!(ctx, "lib/c.ex", hours(1))
    publish!(ctx)
    marker!(ctx, c, hours(1))
    assert b != c
    assert host_check(ctx) == :current
    assert items(ctx.root) == []
  end

  test "a source it cannot read opens nothing and warns once per error", ctx do
    marker!(ctx, String.duplicate("a", 40), days(8))

    err =
      capture_io(:stderr, fn ->
        assert host_check(ctx) == :unknown
        assert host_check(ctx) == :unknown
      end)

    assert [_] = err |> String.split("\n", trim: true) |> Enum.filter(&(&1 =~ "warning:"))
    assert items(ctx.root) == []
  end

  test "converge_hours: nil and a missing marker open nothing", ctx do
    a = commit!(ctx, "README", days(9))
    marker!(ctx, a, days(8))
    commit!(ctx, "lib/b.ex", days(8))
    publish!(ctx)
    config = put_in(ctx.config, [:health, :converge_hours], nil)

    assert Silences.host_behind(ctx.root, %{now: @now}, config, marker: ctx.marker) == :unknown

    assert Silences.host_behind(ctx.root, %{now: @now}, ctx.config,
             marker: Path.join(ctx.dir, "none")
           ) == :unknown

    assert items(ctx.root) == []
  end
end
