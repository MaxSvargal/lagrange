defmodule Lagrange.Loop.HandBackTest do
  # protects: coding-loop/FR-609 `resume --change` hands a change whose
  # newest code loop ended failed or stalled back to the watch, which starts
  # it once from that loop's branch in a unit; a live loop, a newest loop
  # that ended otherwise or no loop hands nothing back, and a loop that ends
  # failed after the hand-back needs another `resume --change`.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the command runs mix lagrange.loop in the repository, which changes the process cwd"

  require Ash.Query

  alias Lagrange.Loop.Worktree
  alias Lagrange.Loop.Store.{Event, Loop}

  @changes %{
    "c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "1.2 Second"])}),
    "d" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "1.2 Second"])}),
    "e" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])}),
    "f" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})
  }

  # A code loop of `change` at main's head, its branch holding a commit for
  # task `1.1`, finished `outcome` (`nil` keeps it live).
  defp loop!(root, change, outcome) do
    commit = git!(root, ["rev-parse", "HEAD"])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", commit: commit},
        action: :start
      )

    branch = Worktree.branch(change, String.slice(loop.id, 0, 8))
    side = Path.join(Path.dirname(root), "side-#{String.slice(loop.id, 0, 8)}")
    git!(root, ["worktree", "add", "-q", "-b", branch, side, "main"])
    write!(side, "lib/#{change}.ex", "1.1 of #{change}")
    git!(side, ["add", "-A"])
    git!(side, ["commit", "-q", "-m", "#{change}: 1.1"])
    git!(root, ["worktree", "remove", "--force", side])

    finish(root, loop, outcome)
    %{loop: loop, branch: branch}
  end

  defp finish(_root, loop, nil), do: loop

  # A minute ago, past the first wait of a handed-back failure (`coding-loop/FR-302`).
  defp finish(root, loop, :failed) do
    record!(root, loop, "crashed", %{"class" => "change", "error" => "boom"})
    loop = Ash.update!(loop, %{outcome: :failed}, action: :finish)
    at = DateTime.add(DateTime.utc_now(), -60, :second)

    Lagrange.Loop.Repo.query!("UPDATE loops SET finished_at = $1 WHERE id = $2", [
      at,
      Ecto.UUID.dump!(loop.id)
    ])

    %{loop | finished_at: at}
  end

  defp finish(root, loop, :stalled) do
    record!(root, loop, "verdict", %{
      "task" => "1.2",
      "verdict" => "stalled",
      "reason" => "gate red: shard race",
      "base" => loop.commit
    })

    Ash.update!(loop, %{outcome: :stalled}, action: :finish)
  end

  defp finish(_root, loop, outcome), do: Ash.update!(loop, %{outcome: outcome}, action: :finish)

  defp record!(root, loop, kind, data) do
    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, change: hd(loop.changes), kind: kind, data: data},
      action: :record
    )
  end

  defp resume!(root, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["resume", "--change" | args]) end)
    assert_received {:mix_shell, :info, ["lifted " <> _]}
    assert_received {:mix_shell, :info, [said]}
    said
  end

  defp handed_back(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "handed_back")
    |> Ash.read!()
  end

  # A `systemd-run` that records its arguments and runs nothing, and a
  # `systemctl` that answers the version probe.
  defp fakes(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    script!(
      bin,
      "systemd-run",
      ~s(printf '%s\\n' "$*" >> "$\(dirname "$0"\)/systemd-run.calls"\n)
    )

    script!(
      bin,
      "systemctl",
      ~s(case "$*" in *Version*\) echo 255 ;; *\) echo inactive ;; esac\n)
    )

    bin
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp calls(bin) do
    case File.read(Path.join(bin, "systemd-run.calls")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp unit_tick(root, bin),
    do: tick(root, start: :unit, path: bin <> ":" <> System.get_env("PATH", ""))

  defp started(decision, change), do: change in List.flatten(decision.start)

  defp wait(decision, change), do: decision.waiting |> List.keyfind(change, 0) |> elem(1)

  @tag scenario: "coding-loop/FR-609/S1"
  test "a failed change starts again from its branch", %{dir: dir} do
    root = repo!(dir, Map.take(@changes, ["c"]))
    bin = fakes(dir)
    c = loop!(root, "c", :failed)
    run = String.slice(c.loop.id, 0, 8)

    said = resume!(root, ["c", "--by", "orchestrator"])

    assert said =~ "handed loop #{run} of change c back to the watch"
    assert [event] = handed_back(root)
    assert {event.loop_id, event.data["by"]} == {c.loop.id, "orchestrator"}

    decision = unit_tick(root, bin)

    assert decision.start == [["c"]]
    assert [new] = Enum.reject(Ash.read!(Loop), &(&1.id == c.loop.id))
    assert [started] = events(new, "watch_started")
    assert started.data["resumed"] == %{"c" => c.branch}
    assert [call] = calls(bin)
    assert call =~ "--unit lagrange-loop-#{String.slice(new.id, 0, 8)} "
  end

  @tag scenario: "coding-loop/FR-609/S2"
  test "a stalled change behind earlier loops starts once from the stalled branch",
       %{dir: dir} do
    root = repo!(dir, Map.take(@changes, ["d"]))
    _converged = loop!(root, "d", :converged)
    d = loop!(root, "d", :stalled)

    said = resume!(root, ["d"])
    assert said =~ "handed loop #{String.slice(d.loop.id, 0, 8)} of change d back"

    assert tick(root).start == [["d"]]
    assert_received {:started, "code", ["d"], opts}
    assert opts[:from] == %{"d" => d.branch}

    refute started(tick(root), "d")
    refute_received {:started, _, _, _}
  end

  @tag scenario: "coding-loop/FR-609/S3"
  test "a live loop or a converged newest loop hands nothing back", %{dir: dir} do
    root = repo!(dir, Map.take(@changes, ["e", "f"]))
    e = loop!(root, "e", nil)
    f = loop!(root, "f", :converged)

    said_e = resume!(root, ["e"])
    said_f = resume!(root, ["f"])

    assert said_e =~ "handed nothing back: loop #{String.slice(e.loop.id, 0, 8)} of e is live"

    assert said_f =~
             "handed nothing back: the newest loop #{String.slice(f.loop.id, 0, 8)} of f ended converged"

    assert handed_back(root) == []

    decision = tick(root)
    refute started(decision, "e")
    refute started(decision, "f")
  end

  @tag scenario: "coding-loop/FR-609/S3"
  test "a change with no loop hands nothing back", %{dir: dir} do
    root = repo!(dir, Map.take(@changes, ["c"]))

    assert resume!(root, ["c"]) =~ "handed nothing back: change c has no code loop"
    assert handed_back(root) == []
  end

  @tag scenario: "coding-loop/FR-609/S4"
  test "one hand-back counts for one start", %{dir: dir} do
    root = repo!(dir, Map.take(@changes, ["c"]), config: "[health: [failed_retries: 1]]")
    _c = loop!(root, "c", :failed)
    resume!(root, ["c", "--by", "orchestrator"])

    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    finish(root, opts[:loop], :failed)

    decision = tick(root)

    refute started(decision, "c")
    refute_received {:started, _, _, _}
    assert wait(decision, "c") =~ "mix lagrange.loop resume --change c"
  end
end
