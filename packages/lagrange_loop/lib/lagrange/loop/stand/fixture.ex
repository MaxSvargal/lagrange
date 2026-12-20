defmodule Lagrange.Loop.Stand.Fixture do
  @moduledoc """
  The stand's fixtures (`coding-loop/FR-2188`): a product repository with
  changes, git that reaches bare repositories, plan files, reviewer steps
  and the scripted check that fails on a file holding `RED` and fails a
  gaming step on one holding `GAMING`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Worktree}

  defp in_slot_gate(loop, default) do
    loop = if loop =~ "finish_gate:", do: loop, else: prefixed(loop, ~s(finish_gate: "prepush"))
    if default == true or loop =~ "task_gate:", do: loop, else: prefixed(loop, "task_gate: :sync")
  end

  defp prefixed(loop, entry), do: String.replace_prefix(String.trim(loop), "[", "[#{entry}, ")

  @doc """
  A git repository under `dir` on `main` with `changes`: `%{name =>
  %{tasks: text, contract: yaml, files: %{path => content}, radius:}}`,
  `config:` (the `loop:` section's source), `openspec:` (the `openspec:`
  section's source) and `files:`. A change may also carry `meta:` (more
  metadata lines), `design:`, and `tasks: nil` for no `tasks.md`. The
  checkout holds a `lagrange-lane-protocol` skill unless `protocol: false`.
  A `config:` that names no `finish_gate:` gets `finish_gate: "prepush"`, a
  finish gate apart from the task gate, and one that names no `task_gate:`
  gets `task_gate: :sync` unless `gate_default: true` keeps the loop's
  default (`coding-loop/FR-2069`).
  """
  def repo!(dir, changes, opts \\ []) do
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["config", "user.email", "loop@example.com"])
    git!(root, ["config", "user.name", "Loop"])
    git!(root, ["config", "commit.gpgsign", "false"])
    write!(root, ".git/info/exclude", "/_build/\n/deps/\n")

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

  @doc "The files of a plan of `change`: design, tasks of `lines` and the proposed contract."
  def plan_files(change, lines \\ ["1.1 Do the work {tokens: 1000}"], contract \\ contract_of([])) do
    dir = "openspec/changes/#{change}/"

    %{
      (dir <> "design.md") => "# Design\n",
      (dir <> "tasks.md") => tasks(lines),
      (dir <> "proposed/contract.yaml") => contract
    }
  end

  @doc "A reviewer step that reads ten files and answers `verdict` with `findings`."
  def verdict(verdict, findings \\ []),
    do: %{
      note: %{"verdict" => verdict, "findings" => findings, "summary" => "judged"},
      calls: [{1000, List.duplicate("Read", 10)}]
    }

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
end
