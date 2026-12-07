defmodule Lagrange.Loop.PinnedInputsTest do
  # protects: coding-loop/FR-298 the finish gate checks the inputs the loop
  # pinned: a merged base, a moved lock or a finished conflict merge moves the
  # pin before the check.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Git, Runner}
  alias Lagrange.Loop.Store.Loop

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  defp land!(root, path, body) do
    write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land #{path}"])
    git!(root, ["rev-parse", "HEAD"])
  end

  defp two_tasks(dir, opts \\ []) do
    repo!(
      dir,
      %{
        "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/app.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
      },
      opts
    )
  end

  # A check that reports, for each run, the commit its base names and the
  # loop's pin as the store holds them when the check runs.
  defp pin_check(test) do
    fn wt, gate, base, _opts ->
      send(test, {:checked, gate, Git.commit(wt, base), pinned(wt)})
      check(wt)
    end
  end

  defp pinned(wt) do
    short = Path.basename(wt)

    Loop
    |> Ash.read!()
    |> Enum.find(&String.starts_with?(&1.id, short))
    |> then(&(&1 && &1.commit))
  end

  defp pinned_lock(wt) do
    short = Path.basename(wt)

    Loop
    |> Ash.read!()
    |> Enum.find(&String.starts_with?(&1.id, short))
    |> then(&(&1 && &1.lock))
  end

  defp sha(text), do: :crypto.hash(:sha256, text) |> Base.encode16(case: :lower)

  defp moved(loop),
    do:
      for(
        e <- events(loop, "base_merged"),
        e.data["pinned"],
        do: {e.data["pinned_from"], e.data["pinned"]}
      )

  @tag scenario: "coding-loop/FR-298/S2"
  test "merging the base moves the pin", %{dir: dir} do
    root = two_tasks(dir)
    a = git!(root, ["rev-parse", "main"])
    test = self()

    steps = [
      %{
        write: %{"lib/app.ex" => "a"},
        run: fn _ -> send(test, {:landed, land!(root, "lib/landed.ex", "landed")}) end
      },
      %{write: %{"lib/b.ex" => "b"}}
    ]

    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], steps, check: pin_check(test))
    assert_received {:landed, b}

    assert Ash.get!(Loop, loop.id).commit == b
    assert moved(loop) == [{a, b}]
    assert_received {:checked, _, ^b, ^b}
  end

  @tag scenario: "coding-loop/FR-298/S3"
  test "a moved lock is fetched before the check", %{dir: dir} do
    root = two_tasks(dir, files: %{"mix.lock" => "l1\n"})
    test = self()
    {l1, l2} = {sha("l1\n"), sha("l2\n")}

    refetch = fn wt ->
      send(test, {:fetched, File.read!(Path.join(wt, "mix.lock"))})
      :ok
    end

    check = fn wt, _gate, _base, _opts ->
      send(test, {:checked_lock, pinned_lock(wt)})
      check(wt)
    end

    steps = [
      %{write: %{"lib/app.ex" => "a", "mix.lock" => "l2\n"}},
      %{write: %{"lib/b.ex" => "b"}}
    ]

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], steps, check: check, refetch: refetch)

    assert_received {:fetched, "l2\n"}
    assert_received {:checked_lock, ^l2}
    refute_received {:fetched, _}
    assert Ash.get!(Loop, loop.id).lock == l2

    assert [%{"from" => ^l1, "to" => ^l2, "fetch" => "ok"}] =
             for(e <- events(loop, "lock_moved"), do: e.data)
  end

  @tag subject: "Lagrange.Loop.Inputs.relock/3/before-the-turn-after-a-base-merge"
  test "a lock the base merge moved is fetched before the next turn", %{dir: dir} do
    root = two_tasks(dir, files: %{"mix.lock" => "l1\n"})
    test = self()
    {l1, l2} = {sha("l1\n"), sha("l2\n")}

    refetch = fn wt ->
      send(test, {:fetched, File.read!(Path.join(wt, "mix.lock"))})
      :ok
    end

    steps = [
      %{write: %{"lib/app.ex" => "a"}, run: fn _ -> land!(root, "mix.lock", "l2\n") end},
      %{
        write: %{"lib/b.ex" => "b"},
        run: fn r -> send(test, {:turn, File.read!(Path.join(r.cwd, "mix.lock"))}) end
      }
    ]

    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], steps, refetch: refetch)

    assert [{:fetched, "l2\n"}, {:turn, "l2\n"}] = inbox()
    assert Ash.get!(Loop, loop.id).lock == l2

    assert [%{"from" => ^l1, "to" => ^l2, "fetch" => "ok"}] =
             for(e <- events(loop, "lock_moved"), do: e.data)
  end

  defp inbox(acc \\ []) do
    receive do
      {tag, _} = m when tag in [:fetched, :turn] -> inbox([m | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "coding-loop/FR-298/S6"
  test "a conflict merge a turn finished moves the pin", %{dir: dir} do
    root = two_tasks(dir)
    test = self()
    scr = "openspec/changes/c/scr/001-needs-the-base.md"

    resolve = %{
      write: %{"lib/b.ex" => "b"},
      run: fn r ->
        write!(r.cwd, "lib/app.ex", "both sides\n")
        git!(r.cwd, ["add", "lib/app.ex"])
        git!(r.cwd, ["commit", "-q", "--no-edit"])
        [ref] = Regex.run(~r{refs/loop/\S+?(?=[`\s])}, r.prompt)
        git!(r.cwd, ["cherry-pick", "--no-commit", ref])
        git!(r.cwd, ["reset", "-q"])
      end
    }

    steps = [
      %{write: %{"lib/app.ex" => "loop side\n"}},
      %{write: %{"lib/b.ex" => "wip", scr => "evidence: needs the base"}},
      resolve
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    a = Ash.get!(Loop, loop.id).commit
    b = land!(root, "lib/app.ex", "main side\n")
    run = Enum.find(runs(loop), &(&1.state == :waiting))

    assert {:ok, :converged} =
             Runner.answer(root, String.slice(run.id, 0, 8), "merge the base and resolve",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: pin_check(test)
             )

    assert [%{data: %{"paths" => ["lib/app.ex"]}}] = events(loop, "base_conflict")
    assert moved(loop) == [{a, b}]
    assert Ash.get!(Loop, loop.id).commit == b
    assert_received {:checked, _, ^b, ^b}
  end

  @tag scenario: "coding-loop/FR-298/S7"
  test "a merge of origin/green older than the pin leaves the pin", %{dir: dir} do
    root = two_tasks(dir)
    git!(root, ["update-ref", "refs/remotes/origin/green", "main"])
    g = land!(root, "lib/g.ex", "g")
    b = land!(root, "lib/next.ex", "next")
    test = self()

    steps = [
      %{
        write: %{"lib/app.ex" => "a"},
        run: fn _ -> git!(root, ["update-ref", "refs/remotes/origin/green", g]) end
      },
      %{write: %{"lib/b.ex" => "b"}}
    ]

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], steps,
        preflight: [validate: &__MODULE__.valid/2],
        env: %{},
        check: pin_check(test)
      )

    assert [%{data: %{"base" => "origin/green", "commit" => ^g}}] =
             Enum.filter(events(loop, "base_merged"), &(&1.data["base"] == "origin/green"))

    assert Ash.get!(Loop, loop.id).commit == b
    assert moved(loop) == []
  end

  def valid(_root, _change), do: :ok

  @tag scenario: "coding-loop/FR-298/S7"
  test "the landing's rebase moves the pin forward before the grade", %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "c" =>
            planned("status: approved\n", %{
              tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
              spec: @spec_text,
              radius: "coupled"
            })
        },
        config: @config
      )

    b = git!(root, ["rev-parse", "main"])
    test = self()

    steps = [
      %{
        write: %{"lib/c1.ex" => "ok 1"},
        run: fn _ -> send(test, {:landed, land!(root, "lib/other.ex", "other")}) end
      }
    ]

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], steps, review: [verdict("pass")], check: pin_check(test))

    assert_received {:landed, d}
    assert moved(loop) == [{b, d}]
    assert Ash.get!(Loop, loop.id).commit == d
    assert_received {:checked, "prepush", ^d, ^d}
  end

  defp settings_hash(root, commit),
    do: sha(git!(root, ["show", "#{commit}:.gatehouse.exs"]) <> "\n")

  # Main's settings name gate `g2` where the loop's pin names `g1`.
  defp land_g2!(root) do
    text = root |> Path.join(".gatehouse.exs") |> File.read!()
    land!(root, ".gatehouse.exs", String.replace(text, ~s(gate: "g1"), ~s(gate: "g2")))
  end

  # A loop on C waiting on its second task's ask.
  defp waiting!(root, after_answer) do
    steps = [
      %{write: %{"lib/app.ex" => "a"}},
      %{write: %{"lib/b.ex" => "wip", "openspec/changes/c/scr/001-asks.md" => "evidence: x"}},
      after_answer
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    {loop, Enum.find(runs(loop), &(&1.state == :waiting)), script}
  end

  defp gates(test) do
    fn wt, gate, _base, _opts ->
      send(test, {:gate, gate})
      check(wt)
    end
  end

  @tag scenario: "coding-loop/FR-298/S2"
  test "merging the base moves the settings hash with the pin", %{dir: dir} do
    root = two_tasks(dir, config: ~s([gate: "g1"]))
    a = git!(root, ["rev-parse", "main"])
    test = self()

    steps = [
      %{write: %{"lib/app.ex" => "a"}, run: fn _ -> send(test, {:landed, land_g2!(root)}) end},
      %{write: %{"lib/b.ex" => "b"}}
    ]

    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], steps)
    assert_received {:landed, b}
    {ca, cb} = {settings_hash(root, a), settings_hash(root, b)}
    assert ca != cb

    assert %{commit: ^b, config: ^cb} = Ash.get!(Loop, loop.id)

    assert [%{"pinned_from" => ^a, "pinned" => ^b, "config_from" => ^ca, "config" => ^cb}] =
             for(e <- events(loop, "base_merged"), e.data["pinned"], do: e.data)
  end

  @tag scenario: "coding-loop/FR-298/S4"
  test "an answer runs on the pinned settings", %{dir: dir} do
    root = two_tasks(dir, config: ~s([gate: "g1"]))
    {_loop, run, script} = waiting!(root, %{write: %{"lib/b.ex" => "b"}})
    land_g2!(root)

    assert {:ok, :converged} =
             Runner.answer(root, String.slice(run.id, 0, 8), "go on",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: gates(self())
             )

    assert_received {:gate, "g1"}
    refute_received {:gate, "g2"}
  end

  @tag scenario: "coding-loop/FR-298/S4"
  test "settings whose hash differs from the pin leave the run waiting", %{dir: dir} do
    root = two_tasks(dir, config: ~s([gate: "g1"]))
    {loop, run, script} = waiting!(root, %{write: %{"lib/b.ex" => "b"}})
    found = settings_hash(root, "main")
    pinned = String.duplicate("0", 64)
    Ash.update!(Ash.get!(Loop, loop.id), %{config: pinned}, action: :rebase)

    assert {:error, text} =
             Runner.answer(root, String.slice(run.id, 0, 8), "go on",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: gates(self())
             )

    assert text =~ pinned
    assert text =~ found
    refute_received {:gate, _}
    assert Ash.get!(Lagrange.Loop.Store.TaskRun, run.id).state == :waiting

    assert [%{"pinned" => ^pinned, "found" => ^found}] =
             for(e <- events(loop, "settings_refused"), do: e.data)
  end
end
