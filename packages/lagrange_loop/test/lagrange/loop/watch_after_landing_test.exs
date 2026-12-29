defmodule Lagrange.Loop.WatchAfterLandingTest do
  # protects: coding-loop/FR-684 a tick never waits for an after-landing command: under units the
  # commands run in a unit of their own, one per checkout, for the newest head only, and a slow one
  # holds no start and ends with no watch.
  use Lagrange.Loop.Case,
    async: false,
    reason: "changes the working directory to run the mix task"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Inbox, UnitManager, Watch}
  alias Lagrange.Loop.Store.Event

  defp tick!(root, bin) do
    Watch.tick(root,
      base: "main",
      worktrees: Path.join(Path.dirname(root), "worktrees"),
      path: Enum.join([bin, System.get_env("PATH", "")], ":"),
      elixir_lib: Path.join([Path.dirname(bin), "lib", "elixir"])
    )
  end

  defp stand!(dir, command) do
    root =
      repo!(dir, %{"c" => planned("status: approved\n", %{spec: nil})},
        config: "[after_landing: #{inspect([command])}]"
      )

    bin = UnitManager.manager!(dir, [])

    for exe <- ~w(mix elixir) do
      File.write!(Path.join(bin, exe), "#!/bin/sh\nexit 0\n")
      File.chmod!(Path.join(bin, exe), 0o755)
    end

    {root, bin}
  end

  defp land!(root, name) do
    write!(root, name <> ".txt", name)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", name])
    commit(root, "main")
  end

  defp started(bin),
    do: Enum.filter(UnitManager.commands(bin), &(&1 =~ "lagrange.loop after_landing"))

  # What systemd does with the started unit: its command runs, then the unit is collected.
  defp unit_runs!(root, bin) do
    File.cd!(root, fn ->
      capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(~w(after_landing --base main)) end)
    end)

    for unit <- Path.wildcard(Path.join(bin, "units/lagrange-after-landing-*")),
        do: File.rm!(unit)
  end

  defp landing_events(root),
    do:
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.read!()
      |> Enum.filter(&(&1.kind == "after_landing"))
      |> Enum.map(&{&1.data["head"], &1.data["exit"]})

  defp items(root),
    do: for(i <- Inbox.items(root), String.starts_with?(i.key || "", "after-landing:"), do: i)

  test "a slow command runs in its own unit, the tick starts a change, the newest head runs once",
       %{dir: dir} do
    log = Path.join(dir, "ran.log")
    {root, bin} = stand!(dir, ["sh", "-c", "echo ran >> #{log}; exit 1"])

    assert tick!(root, bin).start == [["c"]]
    assert [call] = started(bin)
    assert call == "#{bin}/mix lagrange.loop after_landing --base main"
    refute File.exists?(log)

    land!(root, "b")
    newest = land!(root, "d")
    tick!(root, bin)
    assert [_] = started(bin)

    unit_runs!(root, bin)
    assert landing_events(root) == [{newest, 1}]
    assert [%{addressee: "orchestrator"} = item] = items(root)
    assert item.reason =~ String.slice(newest, 0, 12)

    tick!(root, bin)
    assert [_] = started(bin)

    land!(root, "e")
    tick!(root, bin)
    assert [_, _] = started(bin)
  end
end
