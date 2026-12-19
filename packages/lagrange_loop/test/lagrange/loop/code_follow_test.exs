# protects: coding-loop/FR-966 a landing of loop code moves the loop's
# checkout and units onto it between turns, and only then; coding-loop/FR-10318
# a failed restart stays named and is tried again at the next tick.
defmodule Lagrange.Loop.CodeFollowTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land.Store
  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.Event

  defmodule Units do
    @moduledoc false
    def turns(_root, _opts), do: Process.get(:code_follow_turns, 0)

    def run(argv, _opts) do
      send(self(), {:systemd_run, argv})

      if Process.get(:code_follow_restart_fails),
        do: {"Failed to connect to bus", 1},
        else: {"", 0}
    end
  end

  # A checkout on `main` at its fixture commit A, the followed `origin/green`
  # at B, which touches `path`, and B in the land log.
  defp landed!(dir, path) do
    root = repo!(dir, %{})
    a = commit(root, "HEAD")
    write!(root, path, "landed\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land"])
    b = commit(root, "main")
    git!(root, ["reset", "-q", "--hard", a])
    git!(root, ["update-ref", "refs/remotes/origin/green", b])
    Store.log(Store.dir(root), %{"branch" => "loop/x", "outcome" => "landed", "merge" => b})
    {root, a, b}
  end

  defp follow_tick(root, compile),
    do: tick(root, code_follow: [units: Units, compile: compile, unit: "lagrange-loop-product"])

  defp compiles(log), do: ["sh", "-c", "echo compiled >> #{log}"]

  defp compiled(log) do
    case File.read(log) do
      {:ok, text} -> length(String.split(text, "\n", trim: true))
      {:error, :enoent} -> 0
    end
  end

  defp follows(root),
    do:
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.read!()
      |> Enum.filter(&(&1.kind == "code_follow"))

  defp items(root),
    do: root |> Inbox.items() |> Enum.filter(&String.starts_with?(&1.key || "", "code-follow:"))

  @tag scenario: "coding-loop/FR-966/S1"
  test "a landing of loop code is followed after the turn", %{dir: dir} do
    {root, a, b} = landed!(dir, "packages/lagrange_loop/lib/x.ex")
    log = Path.join(dir, "compile.log")

    Process.put(:code_follow_turns, 1)
    follow_tick(root, compiles(log))

    assert commit(root, "HEAD") == a
    assert compiled(log) == 0
    refute_received {:systemd_run, _}
    assert follows(root) == []

    Process.put(:code_follow_turns, 0)
    follow_tick(root, compiles(log))

    assert commit(root, "HEAD") == b
    assert compiled(log) == 1
    assert_received {:systemd_run, ["--user" | _] = argv}
    shown = Enum.join(argv, " ")
    assert shown =~ "systemctl --user daemon-reload"
    assert shown =~ "systemctl --user restart"
    assert "lagrange-loop-product.service" in argv

    assert [event] = follows(root)
    assert {event.data["old"], event.data["new"], event.data["result"]} == {a, b, "restarted"}
    assert is_integer(event.data["seconds"])
    assert items(root) == []

    follow_tick(root, compiles(log))
    assert compiled(log) == 1
    refute_received {:systemd_run, _}
    assert length(follows(root)) == 1
  end

  @tag scenario: "coding-loop/FR-966/S2"
  test "a landing that touches no loop code moves nothing", %{dir: dir} do
    {root, a, _b} = landed!(dir, "docs/a.md")
    log = Path.join(dir, "compile.log")

    follow_tick(root, compiles(log))

    assert commit(root, "HEAD") == a
    assert compiled(log) == 0
    refute_received {:systemd_run, _}
    assert follows(root) == []
    assert items(root) == []
  end

  @tag scenario: "coding-loop/FR-966/S3"
  test "a dirty checkout is kept and named", %{dir: dir} do
    {root, a, _b} = landed!(dir, "packages/lagrange_loop/lib/x.ex")
    log = Path.join(dir, "compile.log")
    write!(root, "lib/app.ex", "defmodule App do\n  # held work\nend\n")

    follow_tick(root, compiles(log))

    assert commit(root, "HEAD") == a
    assert File.read!(Path.join(root, "lib/app.ex")) =~ "held work"
    assert compiled(log) == 0
    refute_received {:systemd_run, _}
    assert [item] = items(root)
    assert item.key == "code-follow:" <> root
    assert item.reason =~ "uncommitted"
    assert item.reason =~ "lib/app.ex"
  end

  @tag scenario: "coding-loop/FR-966/S4"
  test "a failed compile restarts nothing", %{dir: dir} do
    {root, a, b} = landed!(dir, "packages/lagrange_loop/lib/x.ex")
    log = Path.join(dir, "compile.log")
    failing = ["sh", "-c", "echo compiled >> #{log}; echo boom; exit 1"]

    follow_tick(root, failing)

    refute_received {:systemd_run, _}
    assert commit(root, "HEAD") == a
    assert [item] = items(root)
    assert item.key == "code-follow:" <> root
    assert item.reason =~ "compile"
    assert item.reason =~ "boom"

    assert [event] = follows(root)

    assert {event.data["old"], event.data["new"], event.data["result"]} ==
             {a, b, "compile_failed"}

    follow_tick(root, failing)
    assert compiled(log) == 1
    refute_received {:systemd_run, _}
  end

  @tag scenario: "coding-loop/FR-10318/S1"
  test "a failed restart stays named and is tried again at the next tick", %{dir: dir} do
    {root, a, b} = landed!(dir, "packages/lagrange_loop/lib/x.ex")
    log = Path.join(dir, "compile.log")

    Process.put(:code_follow_restart_fails, true)
    follow_tick(root, compiles(log))

    assert commit(root, "HEAD") == b
    assert_received {:systemd_run, _}
    assert [item] = items(root)
    assert item.reason =~ "Failed to connect to bus"

    Process.delete(:code_follow_restart_fails)
    follow_tick(root, compiles(log))

    assert_received {:systemd_run, argv}
    assert "lagrange-loop-product.service" in argv
    assert compiled(log) == 1
    assert items(root) == []

    assert Enum.map(follows(root), &{&1.data["old"], &1.data["new"], &1.data["result"]}) ==
             [{a, b, "restart_failed"}, {a, b, "restarted"}]

    follow_tick(root, compiles(log))
    refute_received {:systemd_run, _}
  end
end
