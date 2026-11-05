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
      @moduletag :tmp_dir
      import Lagrange.Loop.Case
      alias Lagrange.Loop.Test.ScriptedAgent
    end
  end

  # Every loop test reads a host profile path that holds no file, so a
  # profile on the machine running the tests never reaches it.
  setup %{tmp_dir: dir} do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => Path.join(dir, "no_loop_host.exs")})
    {:ok, dir: dir}
  end

  @doc """
  A git repository under `dir` on `main` with `changes`: `%{name =>
  %{tasks: text, contract: yaml, files: %{path => content}, radius:}}`,
  `config:` (the `loop:` section's source) and `files:`. The checkout
  holds a `lagrange-lane-protocol` skill unless `protocol: false`.
  """
  def repo!(dir, changes, opts \\ []) do
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["config", "user.email", "loop@example.com"])
    git!(root, ["config", "user.name", "Loop"])
    git!(root, ["config", "commit.gpgsign", "false"])

    loop = Keyword.get(opts, :config, "[]")
    base = if b = opts[:base], do: "base: #{inspect(b)},\n", else: ""

    write!(root, ".gatehouse.exs", """
    [
      #{base}extensions: [Lagrange.Loop.Config],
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
      write!(root, Path.join(dir, "tasks.md"), change.tasks)
      write!(root, Path.join(dir, "proposal.md"), "# #{name}\n")

      write!(
        root,
        Path.join(dir, ".openspec.yaml"),
        "schema: lagrange\nblast_radius: #{Map.get(change, :radius, "coupled")}\n"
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

  def git!(dir, args, env \\ []), do: Git.run!(dir, args, env: env)

  @doc "Runs the loop with the scripted coder `steps` and the scripted check; `{result, script}`."
  def run_loop(root, changes, steps, opts \\ []) do
    script = ScriptedAgent.start(steps)
    test = self()

    opts =
      Keyword.merge(
        [
          agent: ScriptedAgent,
          agent_opts: [script: script],
          check: fn dir, gate, base ->
            check = check(dir)
            send(test, {:check, gate, base, check.tree})
            check
          end,
          prepare: false,
          preflight: false,
          worktrees: Path.join(Path.dirname(root), "worktrees")
        ],
        opts
      )

    {Runner.run(root, changes, opts), script}
  end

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

  @doc "The task runs of `loop`."
  def runs(loop) do
    Lagrange.Loop.Store.TaskRun
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.read!()
  end

  @doc "A tasks.md body of numbered open tasks."
  def tasks(lines), do: "## 1. Work\n\n" <> Enum.map_join(lines, "", &"- [ ] #{&1}\n")

  @doc "The worktree of `loop`."
  def worktree(loop), do: hd(events(loop, "loop_started")).data["worktree"]
end
