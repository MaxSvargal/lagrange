defmodule Lagrange.Loop.Case do
  @moduledoc """
  A loop test: the loop's database in a sandbox, a fixture repository in
  a temp folder, the scripted coder and a scripted check that fails on a
  file holding `RED` and fails a gaming step on one holding `GAMING`.
  """
  use LagrangeTestKit.DataCase, repo: Lagrange.Loop.Repo, imports: false

  alias Lagrange.Loop.{Git, Runner}
  alias Lagrange.Loop.Stand.ScriptedAgent

  using do
    quote do
      @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
      import Lagrange.Loop.Case
      alias Lagrange.Loop.Stand.ScriptedAgent
    end
  end

  # Every loop test reads a host profile path that holds no file, so a
  # profile on the machine running the tests never reaches it. The verdict
  # stream is the test's own, so a park never reaches the host's. The
  # actor is a person, named, since an unset actor inside an agent harness
  # is an agent (`verification/FR-1312`); the loop flag and the session id
  # read as unset. A test that needs another declares it, over these and
  # over its `env:` tag's.
  setup %{tmp_dir: dir} = context do
    LagrangeTestKit.Env.with_env(
      Map.merge(
        %{
          "LAGRANGE_LOOP_HOST" => Path.join(dir, "no_loop_host.exs"),
          "LAGRANGE_VERDICTS" => Path.join([dir, "verdicts", "stream.jsonl"]),
          "GATEHOUSE_ACTOR" => "person",
          "GATEHOUSE_LOOP" => nil,
          "LAGRANGE_SESSION_ID" => nil
        },
        Map.new(context[:env] || %{}, fn {name, value} -> {to_string(name), value} end)
      )
    )

    {:ok, dir: dir}
  end

  alias Lagrange.Loop.Stand.Fixture

  defdelegate repo!(dir, changes, opts \\ []), to: Fixture
  defdelegate write!(root, path, body), to: Fixture
  defdelegate git!(dir, args, env \\ []), to: Fixture
  defdelegate git(dir, args), to: Fixture
  defdelegate commit(dir, ref), to: Fixture

  defdelegate plan_files(
                change,
                lines \\ ["1.1 Do the work {tokens: 1000}"],
                contract \\ Fixture.contract_of([])
              ),
              to: Fixture

  defdelegate verdict(verdict, findings \\ []), to: Fixture
  defdelegate check(dir), to: Fixture
  defdelegate tasks(lines), to: Fixture
  defdelegate planned(meta \\ "status: approved\n", extra \\ %{}), to: Fixture
  defdelegate contract_of(resources, apps \\ []), to: Fixture

  # A gate of the base in its `loop-base-` worktree runs `base_check`, green unless the test gives one.
  defp on_base(check, base_check) do
    fn dir, gate, base, opts ->
      if Path.basename(dir) =~ "loop-base-",
        do: base_check.(dir, gate, base, opts),
        else: check.(dir, gate, base, opts)
    end
  end

  @doc """
  Runs the loop with the scripted coder `steps` and the scripted check; `{result, script}`.
  `base_check:` is the check of a base the runner grades, green by default.
  """
  def run_loop(root, changes, steps, opts \\ []) do
    script = ScriptedAgent.start(steps)
    test = self()
    {review, opts} = Keyword.pop(opts, :review)

    review =
      cond do
        is_pid(review) -> [review: [agent_opts: [script: review]]]
        review -> [review: [agent_opts: [script: ScriptedAgent.start(review)]]]
        true -> []
      end

    opts =
      Keyword.merge(
        [
          agent: ScriptedAgent,
          agent_opts: [script: script],
          check: fn dir, gate, base, _opts ->
            check = check(dir)
            send(test, {:check, gate, base, check.tree})
            check
          end,
          prepare: false,
          preflight: false,
          load_reader: fn -> %{load: 0.0, cores: 1, proof: false} end,
          land: review != [],
          worktrees: Path.join(Path.dirname(root), "worktrees")
        ] ++ review,
        opts
      )

    {base_check, opts} = Keyword.pop(opts, :base_check, fn dir, _, _, _ -> check(dir) end)
    opts = Keyword.update!(opts, :check, &on_base(&1, base_check))

    {Runner.run(root, changes, opts), script}
  end

  @doc """
  Runs a plan run of `change` with the scripted planner `steps`, the
  scripted check and no `openspec` CLI; `{result, script}`.
  `review: steps` scripts the plan reviewer in its own script.
  """
  def run_plan(root, change, steps, opts \\ []) do
    script = ScriptedAgent.start(steps)
    {review, opts} = Keyword.pop(opts, :review)

    review =
      if review, do: [review: [agent_opts: [script: ScriptedAgent.start(review)]]], else: []

    opts =
      Keyword.merge(
        [
          agent: ScriptedAgent,
          agent_opts: [script: script],
          check: fn dir, _gate, _base, _opts -> check(dir) end,
          prepare: false,
          preflight: false,
          base: "main",
          plan_validate: fn _dir, _change -> [] end,
          worktrees: Path.join(Path.dirname(root), "worktrees")
        ] ++ review,
        opts
      )

    {Lagrange.Loop.PlanRun.run(root, change, opts), script}
  end

  @doc "A draft change with a proposal and a spec and no plan; `meta` its metadata lines."
  def unplanned(meta \\ "status: draft\n"),
    do: %{spec: "## ADDED Requirements\n", meta: meta}

  @doc "The metadata of `change` on `root`'s checkout."
  def meta(root, change),
    do: File.read!(Path.join([root, "openspec", "changes", change, ".openspec.yaml"]))

  @doc """
  One turn of the real agent CLI for a CLI-tier test, flunking with the
  sign-in hint when the CLI is not signed in instead of an assertion diff.
  """
  def cli_turn!(request, opts \\ []) do
    case Lagrange.Loop.Agent.Cli.turn(request, opts) do
      {:ok, turn} -> turn
      {:error, reason} when is_binary(reason) -> ExUnit.Assertions.flunk(reason)
      {:error, reason} -> ExUnit.Assertions.flunk("agent CLI turn failed: #{inspect(reason)}")
    end
  end

  @doc "The commits of `branch` in `root` since `base`, oldest first, as subjects."
  def subjects(root, branch, base \\ "main") do
    root
    |> Git.run!(["log", "--reverse", "--format=%s", "#{base}..#{branch}"])
    |> String.split("\n", trim: true)
  end

  @doc "The events of `loop`, in order."
  def events(loop) do
    Lagrange.Loop.Store.Event
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.read!()
  end

  def events(loop, kind), do: Enum.filter(events(loop), &(&1.kind == kind))

  @doc """
  The `waiting` loop that holds `change` in `root`, started over `change`
  and parked when no loop holds it: one live loop per change
  (`coding-loop/FR-293`), so the runs a test parks on one change share it.
  """
  def parked_loop!(root, change, kind \\ "code") do
    require Ash.Query
    alias Lagrange.Loop.Store.{Lease, Loop, LoopMove}

    case Lease |> Ash.Query.filter(repo_root == ^root and change == ^change) |> Ash.read!() do
      [lease] ->
        Ash.get!(Loop, lease.loop_id)

      [] ->
        Loop
        |> Ash.create!(%{repo_root: root, changes: [change], base: "main", kind: kind},
          action: :start
        )
        |> LoopMove.park()
        |> elem(1)
    end
  end

  @doc "The task runs of `loop`."
  def runs(loop) do
    Lagrange.Loop.Store.TaskRun
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.read!()
  end

  @doc "Archives `name` under `root`'s archive folder in one commit."
  def archive!(root, name) do
    dir = "openspec/changes/archive/2026-01-01-#{name}"
    write!(root, dir <> "/proposal.md", "# #{name}\n")

    write!(
      root,
      dir <> "/.openspec.yaml",
      "schema: lagrange\nstatus: approved\nblast_radius: contained\n"
    )

    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "archive #{name}"])
  end

  @doc """
  One read of the base by the watch, recording each start as
  `{:started, kind, changes, opts}` to the test instead of running it.
  """
  def tick(root, opts \\ []) do
    test = self()

    Lagrange.Loop.Watch.tick(
      root,
      Keyword.merge(
        [
          base: "main",
          worktrees: Path.join(Path.dirname(root), "worktrees"),
          start: fn kind, changes, o -> send(test, {:started, kind, changes, o}) end
        ],
        opts
      )
    )
  end

  @doc """
  A product with `changes` and `files` in one commit and the watch's clone of
  it: `{product, clone}`.
  """
  def cloned!(dir, changes, files) do
    seed = repo!(dir, changes, files: files)
    clone = Path.join(dir, "clone")
    git!(dir, ["clone", "-q", seed, clone])
    git!(clone, ["config", "user.email", "loop@example.com"])
    git!(clone, ["config", "user.name", "Loop"])
    git!(clone, ["config", "commit.gpgsign", "false"])
    {seed, clone}
  end

  @doc "Commits `files` (`{path, body}`) on `root`'s branch: the new commit."
  def lands!(root, files) do
    for {path, body} <- files, do: write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land"])
    Git.commit(root, "HEAD")
  end

  @doc "A run of `change` in `root` whose ask a person answered: its delivery is due."
  def answered!(root, change) do
    alias Lagrange.Loop.Store.{Loop, TaskRun}
    loop = Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)
    Ash.update!(loop, %{outcome: :waiting}, action: :finish)

    run =
      TaskRun
      |> Ash.create!(
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: "1.1",
          branch: "loop/" <> change
        },
        action: :start
      )
      |> Ash.update!(%{ask: "which table holds the rows of #{change}?"}, action: :park)

    {:ok, :decided, _} =
      Lagrange.Loop.Decide.decide(root, {:run, run.id}, "go on", person: "ann", surface: "cli")

    run
  end

  @doc """
  Ticks `root` until its next build, made beside the ticks
  (`Lagrange.Loop.NextBuild`), is no longer under way: the decision of the last
  tick, or `:restart` when the watch exited 75. `opts` as `tick/2`; its
  `mix compile` is green unless `:cmd` says otherwise.
  """
  def ticked(root, opts, left \\ 400) do
    opts = Keyword.put_new(opts, :cmd, fn _args, _dir -> {"", 0} end)
    decision = tick(root, opts)

    case Process.get({Lagrange.Loop.NextBuild, root}) do
      {:running, _target, _pid, _ref} when left > 0 ->
        Process.sleep(25)
        ticked(root, opts, left - 1)

      _ ->
        decision
    end
  catch
    :exit, {:shutdown, 75} -> :restart
  end

  @doc "The worktree of `loop`."
  def worktree(loop), do: hd(events(loop, "loop_started")).data["worktree"]

  @doc "`Lagrange.Loop.Stand.World.new/3` whose tasks run under the test's supervisor."
  def stand_world(dir, changes, opts \\ []) do
    sup =
      ExUnit.Callbacks.start_supervised!(Supervisor.child_spec(Task.Supervisor, id: make_ref()))

    Lagrange.Loop.Stand.World.new(dir, changes, Keyword.put_new(opts, :sup, sup))
  end
end
