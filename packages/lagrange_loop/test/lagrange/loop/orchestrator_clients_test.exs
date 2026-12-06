defmodule Lagrange.Loop.OrchestratorClientsTest do
  # protects: coding-loop/FR-197 the loop starts, runs, parks and starts
  # again with no client, and no ledger row, presence or session steers it.
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Lagrange.Loop.Orchestrator
  alias Lagrange.Loop.Store.{Event, LedgerEntry, TaskRun}

  # The repositories of a test share the machine's limit (`coding-loop/FR-522`):
  # the test sets one that holds them all, never the host's cores.
  setup do
    Lagrange.Loop.Limits.set_turns(8)
  end

  defp spec(n) do
    req = "x/FR-#{200 + n}"

    """
    ## ADDED Requirements

    ### Requirement: `#{req}` - a level #{n}

    The app SHALL keep level #{n}.

    #### Scenario: kept {##{req}/S1}
    - **WHEN** an item is saved
    - **THEN** its level is kept
    """
  end

  defp change(n), do: planned("status: approved\n", %{spec: spec(n)})

  defp repo(dir, name, changes \\ [1, 2, 3]) do
    path = Path.join(dir, name)
    File.mkdir_p!(path)
    root = repo!(path, Map.new(changes, &{"c#{&1}", change(&1)}))
    File.cd!(root, fn -> File.cwd!() end)
  end

  # Approves change `n` on the base, as a person's merge would.
  defp approve!(root, n) do
    dir = "openspec/changes/c#{n}"
    write!(root, "#{dir}/proposal.md", "# c#{n}\n")

    write!(
      root,
      "#{dir}/.openspec.yaml",
      "schema: lagrange\nblast_radius: coupled\nstatus: approved\n"
    )

    for {file, body} <- [
          {"tasks.md", :tasks},
          {"design.md", :design},
          {"contract.yaml", :contract}
        ],
        do: write!(root, "#{dir}/#{file}", change(n)[body])

    write!(root, "#{dir}/specs/x/spec.md", spec(n))
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "approve c#{n}"])
  end

  defp started do
    receive do
      {:started, kind, changes, o} -> [{kind, changes, o[:loop]} | started()]
    after
      0 -> []
    end
  end

  defp parked(root) do
    TaskRun
    |> Ash.Query.filter(repo_root == ^root and state == :waiting)
    |> Ash.read!()
    |> Enum.map(&{&1.change, &1.task, &1.ask})
  end

  defp kinds(started), do: for({kind, changes, _} <- started, do: {kind, changes})

  # A client: a process that reads the brief and then stays connected.
  defp client(root) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:brief, self(), Orchestrator.brief(root).hash})
        receive do: (:never -> :ok)
      end)

    assert_receive {:brief, ^pid, _hash}
    pid
  end

  # c1 lands, c2 parks a question for the person, then c3 is approved
  # on the base and the watch decides its next start.
  defp progress(root, clients) do
    a = tick(root)
    first = started()
    loops = Map.new(first, fn {_, [change], loop} -> {change, loop} end)

    # The clients stop while c1's coder turn runs.
    leave = fn _ -> for pid <- clients, do: Process.exit(pid, :kill) end

    {{:ok, :converged, _}, _} =
      run_loop(root, ["c1"], [%{run: leave, write: %{"lib/c1.ex" => "c1"}}],
        review: [verdict("pass")],
        loop: loops["c1"]
      )

    for pid <- clients, do: refute(Process.alive?(pid))

    {{:ok, :waiting, _}, _} =
      run_loop(
        root,
        ["c2"],
        [
          %{write: %{"lib/c2.ex" => "wip", "openspec/changes/c2/scr/001-why.md" => "which name?"}}
        ],
        loop: loops["c2"]
      )

    approve!(root, 3)

    b = tick(root)
    next = started()

    %{
      first: {a.start, kinds(first)},
      next: {b.start, kinds(next)},
      landed: Path.wildcard(Path.join(root, "openspec/changes/archive/*-c1")) != [],
      parked: parked(root)
    }
  end

  @tag scenario: "coding-loop/FR-197/S1"
  test "the loop progresses with zero clients", %{dir: dir} do
    root = repo(dir, "zero", [1, 2])

    seen = progress(root, [])

    assert seen.first == {[["c1"], ["c2"]], [{"code", ["c1"]}, {"code", ["c2"]}]}
    assert seen.landed
    assert [{"c2", "1.1", ask}] = seen.parked
    assert ask =~ "scr/001-why.md"
    assert seen.next == {[["c3"]], [{"code", ["c3"]}]}
    assert client_entries() == []
    refute Enum.any?(Ash.read!(Event), &(&1.kind == "ledger"))
  end

  @tag scenario: "coding-loop/FR-197/S2"
  test "clients leaving changes nothing", %{dir: dir} do
    alone = progress(repo(dir, "alone", [1, 2]), [])

    root = repo(dir, "watched", [1, 2])
    seen = progress(root, [client(root), client(root)])

    assert seen.first == alone.first
    assert seen.next == alone.next
    assert seen.landed and alone.landed
    assert seen.parked == alone.parked
  end

  @tag scenario: "coding-loop/FR-197/S3"
  test "the ledger does not steer the loop", %{dir: dir} do
    plain = repo(dir, "plain")
    noted = repo(dir, "noted")

    # The plain database decides before the other one holds any entry.
    a = tick(plain)
    first = kinds(started())

    for n <- 1..50 do
      kind = Enum.at(["lane", "merge", "plan", "decision"], rem(n, 4))
      text = "c#{4 - rem(n, 3)} first, then the rest"

      {:ok, _} =
        Orchestrator.put(noted, kind, "k#{n}", text,
          person: "ann",
          data: %{"what" => "w", "why" => "y", "evidence" => ["a.ex"], "undo" => "none"}
        )
    end

    b = tick(noted)
    second = kinds(started())

    assert a.start == b.start
    assert first == second
    assert length(client_entries()) == 50
  end

  defp client_entries,
    do: Enum.reject(Ash.read!(LedgerEntry), &(&1.kind == "vitals" and &1.person == "watch"))
end
