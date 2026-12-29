# protects: coding-loop/FR-684 the watch runs the after-landing commands once
# per base head, and a failing command stops nothing.
defmodule Lagrange.Loop.AfterLandingTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{AfterLanding, Config, Inbox}
  alias Lagrange.Loop.Store.Event

  # A command that appends its name and the checkout's head to `log`, then
  # exits `status`.
  defp command(name, log, status \\ 0),
    do: [
      "sh",
      "-c",
      "echo #{name} $(git rev-parse HEAD) >> #{log}; echo #{name} said; exit #{status}"
    ]

  defp product!(dir, commands) do
    repo!(dir, %{}, config: "[after_landing: #{inspect(commands)}]")
  end

  # Moves `main` of `root` to a new commit: the new head.
  defp land!(root, name) do
    write!(root, name <> ".txt", name)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", name])
    commit(root, "main")
  end

  defp after_tick(root), do: AfterLanding.run(root, Config.load(root), commit(root, "main"))

  defp ran(log) do
    case File.read(log) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&String.split(&1, " "))
      {:error, :enoent} -> []
    end
  end

  defp landing_events(root),
    do:
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.read!()
      |> Enum.filter(&(&1.kind == "after_landing"))

  defp items(root),
    do: root |> Inbox.items() |> Enum.filter(&String.starts_with?(&1.key || "", "after-landing:"))

  @tag scenario: "coding-loop/FR-684/S1"
  test "each command runs once per base head, in order", %{dir: dir} do
    log = Path.join(dir, "ran.log")
    root = product!(dir, [command("c1", log), command("c2", log)])
    assert Config.load(root)[:after_landing] == [command("c1", log), command("c2", log)]
    a = commit(root, "main")

    after_tick(root)
    after_tick(root)
    b = land!(root, "b")
    after_tick(root)

    assert ran(log) == [["c1", a], ["c2", a], ["c1", b], ["c2", b]]

    assert Enum.map(landing_events(root), &{&1.data["command"], &1.data["head"], &1.data["exit"]}) ==
             [
               {Enum.join(command("c1", log), " "), a, 0},
               {Enum.join(command("c2", log), " "), a, 0},
               {Enum.join(command("c1", log), " "), b, 0},
               {Enum.join(command("c2", log), " "), b, 0}
             ]

    assert Enum.all?(landing_events(root), &is_integer(&1.data["seconds"]))
    assert items(root) == []
  end

  @tag scenario: "coding-loop/FR-684/S2"
  test "a failing command opens one item and the next command still runs", %{dir: dir} do
    log = Path.join(dir, "ran.log")
    root = product!(dir, [command("c1", log, 1), command("c2", log)])
    a = commit(root, "main")

    after_tick(root)
    b = land!(root, "b")
    after_tick(root)

    assert ran(log) == [["c1", a], ["c2", a], ["c1", b], ["c2", b]]
    assert [item] = items(root)
    assert item.key == "after-landing: " <> Enum.join(command("c1", log, 1), " ")
    assert item.addressee == "orchestrator"
    assert item.reason =~ String.slice(b, 0, 12)
    assert item.reason =~ "exited 1"
    assert item.reason =~ "c1 said"
  end

  # guards: coding-loop/FR-684 a command the host cut that is never finished at its
  # head, or that opens an item each time.
  test "a cut command runs again at the next tick and opens an item only when cut twice",
       %{dir: dir} do
    log = Path.join(dir, "ran.log")
    cuts = Path.join(dir, "cuts")
    File.write!(cuts, "x")

    cut = "echo c1 >> #{log}; [ ! -s #{cuts} ] || { : > #{cuts}; kill -TERM $$; }"
    root = product!(dir, [["sh", "-c", cut]])

    assert after_tick(root) == :cut
    assert items(root) == []
    assert after_tick(root) == :ran
    assert after_tick(root) == :current
    assert ran(log) == [["c1"], ["c1"]]
    assert Enum.map(landing_events(root), & &1.data["exit"]) == [143, 0]

    land!(root, "b")
    File.write!(cuts, "x")
    assert after_tick(root) == :cut
    File.write!(cuts, "x")
    assert after_tick(root) == :cut
    File.write!(cuts, "x")
    assert after_tick(root) == :cut
    assert [%{reason: reason}] = items(root)
    assert reason =~ "exited 143"

    assert after_tick(root) == :ran
    assert items(root) == []
  end

  test "a list that is not of argument lists is refused", %{dir: dir} do
    root = repo!(dir, %{}, config: ~s([after_landing: ["mix gatehouse.seat.install"]]))
    assert_raise ArgumentError, ~r/after_landing/, fn -> Config.load(root) end
  end

  @tag subject: "Lagrange.Loop.AfterLanding.start/3"
  test "the watch starts the commands off its tick, one run at a time", %{dir: dir} do
    log = Path.join(dir, "ran.log")
    fifo = Path.join(dir, "go")
    {_, 0} = System.cmd("mkfifo", [fifo])
    root = product!(dir, [["sh", "-c", "read x < #{fifo}; echo held >> #{log}"]])
    head = commit(root, "main")

    assert AfterLanding.start(root, Config.load(root), head) == :started
    assert AfterLanding.start(root, Config.load(root), head) == :running
    assert ran(log) == []

    ref = Process.monitor(:global.whereis_name({AfterLanding, root}))
    {_, 0} = System.cmd("sh", ["-c", "echo go > #{fifo}"])
    assert_receive {:DOWN, ^ref, :process, _, _}, 15_000

    assert ran(log) == [["held"]]
    assert [%{data: %{"exit" => 0}}] = landing_events(root)
  end
end
