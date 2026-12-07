defmodule Lagrange.Loop.Case do
  @moduledoc """
  A loop test: the loop's database in a sandbox, a fixture repository in
  a temp folder, the scripted coder and a scripted check that fails on a
  file holding `RED` and fails a gaming step on one holding `GAMING`.
  """
  use LagrangeTestKit.DataCase, repo: Lagrange.Loop.Repo, imports: false

  alias Lagrange.Loop.{Git, Runner, Worktree}
  alias Lagrange.Loop.Test.ScriptedAgent

  using do
    quote do
      @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
      import Lagrange.Loop.Case
      alias Lagrange.Loop.Test.ScriptedAgent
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

  defp in_slot_gate(loop, true), do: loop

  defp in_slot_gate(loop, _default) do
    if loop =~ "task_gate:",
      do: loop,
      else: String.replace_prefix(String.trim(loop), "[", "[task_gate: :sync, ")
  end

  @doc """
  A git repository under `dir` on `main` with `changes`: `%{name =>
  %{tasks: text, contract: yaml, files: %{path => content}, radius:}}`,
  `config:` (the `loop:` section's source), `openspec:` (the `openspec:`
  section's source) and `files:`. A change may also carry `meta:` (more
  metadata lines), `design:`, and `tasks: nil` for no `tasks.md`. The
  checkout holds a `lagrange-lane-protocol` skill unless `protocol: false`.
  A `config:` that names no `task_gate:` gets `task_gate: :sync` unless
  `gate_default: true` keeps the loop's default (`coding-loop/FR-2069`).
  """
  def repo!(dir, changes, opts \\ []) do
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["config", "user.email", "loop@example.com"])
    git!(root, ["config", "user.name", "Loop"])
    git!(root, ["config", "commit.gpgsign", "false"])

    loop = in_slot_gate(Keyword.get(opts, :config, "[]"), opts[:gate_default])
    base = if b = opts[:base], do: "base: #{inspect(b)},\n", else: ""
    openspec = if o = opts[:openspec], do: "openspec: #{o},\n", else: ""

    write!(root, ".gatehouse.exs", """
    [
      #{base}#{openspec}extensions: [Lagrange.Loop.Config#{if opts[:openspec], do: ", Gatehouse.OpenSpec", else: ""}],
      loop: #{loop}
    ]
    """)

    write!(root, "lib/app.ex", "defmodule App do\nend\n")

    if Keyword.get(opts, :protocol, true) do
      write!(
        root,
        ".claude/skills/lagrange-lane-protocol/SKILL.md",
        "---\nname: lagrange-lane-protocol\n---\n"
      )
    end

    for {name, change} <- changes do
      dir = Path.join(["openspec", "changes", name])
      if t = change[:tasks], do: write!(root, Path.join(dir, "tasks.md"), t)
      if d = change[:design], do: write!(root, Path.join(dir, "design.md"), d)
      write!(root, Path.join(dir, "proposal.md"), "# #{name}\n")

      write!(
        root,
        Path.join(dir, ".openspec.yaml"),
        "schema: lagrange\nblast_radius: #{Map.get(change, :radius, "coupled")}\n" <>
          Map.get(change, :meta, "")
      )

      if c = change[:contract], do: write!(root, Path.join(dir, "contract.yaml"), c)
      if s = change[:spec], do: write!(root, Path.join([dir, "specs", "x", "spec.md"]), s)
      for {path, body} <- Map.get(change, :files, %{}), do: write!(root, path, body)
    end

    for {path, body} <- Keyword.get(opts, :files, %{}), do: write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "fixture"])
    root
  end

  def write!(root, path, body) do
    file = Path.join(root, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, body)
  end

  def git!(dir, args, env \\ []), do: Git.run!(dir, explicit(dir) ++ args, env: env)

  @doc "`Lagrange.Loop.Git.run/3` that also reaches a bare repository under `safe.bareRepository=explicit`."
  def git(dir, args), do: Git.run(dir, explicit(dir) ++ args)

  @doc "`Lagrange.Loop.Git.commit/2` through `git/2`."
  def commit(dir, ref) do
    case git(dir, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]) do
      {:ok, sha} -> sha
      {:error, _} -> nil
    end
  end

  defp explicit(dir) do
    if File.regular?(Path.join(dir, "HEAD")) and File.dir?(Path.join(dir, "objects")),
      do: ["--git-dir=."],
      else: []
  end

  @doc "Runs the loop with the scripted coder `steps` and the scripted check; `{result, script}`."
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
          land: review != [],
          worktrees: Path.join(Path.dirname(root), "worktrees")
        ] ++ review,
        opts
      )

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

  @doc "The files of a plan of `change`: design, tasks of `lines` and the proposed contract."
  def plan_files(change, lines \\ ["1.1 Do the work {tokens: 1000}"], contract \\ contract_of([])) do
    dir = "openspec/changes/#{change}/"

    %{
      (dir <> "design.md") => "# Design\n",
      (dir <> "tasks.md") => tasks(lines),
      (dir <> "proposed/contract.yaml") => contract
    }
  end

  @doc "A reviewer step answering `verdict` with `findings`."
  def verdict(verdict, findings \\ []),
    do: %{note: %{"verdict" => verdict, "findings" => findings, "summary" => "judged"}}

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

  @doc "The scripted check of the tree at `dir`."
  def check(dir) do
    files =
      Path.wildcard(Path.join(dir, "**/*"), match_dot: false)
      |> Enum.filter(&File.regular?/1)
      |> Enum.map(&{Path.relative_to(&1, dir), File.read!(&1)})

    red = for {path, body} <- files, String.contains?(body, "RED"), do: path
    gaming = for {path, body} <- files, String.contains?(body, "GAMING"), do: path

    findings =
      Enum.map(
        red,
        &%{step: "format", file: &1, line: 1, message: "RED marker", fix: "mix format"}
      ) ++
        Enum.map(
          gaming,
          &%{step: "test_integrity", file: &1, line: 1, message: "assertions removed", fix: nil}
        )

    %{
      passed: findings == [],
      gaming: gaming != [],
      findings: findings,
      failing: Enum.uniq(Enum.map(findings, & &1.step)),
      tree: Worktree.snapshot_tree(dir)
    }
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

  @doc "A tasks.md body of numbered open tasks."
  def tasks(lines), do: "## 1. Work\n\n" <> Enum.map_join(lines, "", &"- [ ] #{&1}\n")

  @doc """
  A planned change: a proposal, a spec, design, tasks and a contract.
  `meta` holds its metadata lines (default approved); `extra` overrides
  the change's keys.
  """
  def planned(meta \\ "status: approved\n", extra \\ %{}) do
    Map.merge(
      %{
        tasks: tasks(["1.1 Do the work {tokens: 1000}"]),
        design: "# Design\n",
        contract: contract_of([]),
        spec: "## ADDED Requirements\n",
        meta: meta
      },
      extra
    )
  end

  @doc "A contract body listing `resources` as `{module, operation}` and scenarios of `apps`."
  def contract_of(resources, apps \\ []) do
    res =
      if resources == [],
        do: "resources: []\n",
        else:
          "resources:\n" <>
            Enum.map_join(resources, "", fn {m, op} -> "- module: #{m}\n  operation: #{op}\n" end)

    scen =
      if apps == [],
        do: "scenarios: []\n",
        else:
          "scenarios:\n" <>
            Enum.map_join(Enum.with_index(apps, 1), "", fn {app, i} ->
              "- id: x/FR-#{100 + i}/S1\n  test: test/x_test.exs\n  app: #{app}\n"
            end)

    "status: draft\nlevel: platform\nversion: 1\nrequires: []\n" <> res <> scen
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

  @doc "The worktree of `loop`."
  def worktree(loop), do: hd(events(loop, "loop_started")).data["worktree"]
end
