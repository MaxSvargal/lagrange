defmodule Gatehouse.CommitGate do
  @moduledoc """
  The precommit gate on one staged tree, run by the `pre-commit` hook for an
  actor (`testing/FR-1344`): `mix gatehouse.run precommit --tree SHA`.

  A verdict that already stands on the tree decides at once: green passes,
  red refuses. Else the steps run in the checkout when its working tree hash
  is the tree, and otherwise in a shadow worktree checked out at the tree,
  so an unstaged or untracked edit never reaches the verdict. With `ci:
  [first: true]` a check host judges the tree before any step runs here
  (`testing/FR-1456`). The orchestrator's tree that changes only loop state
  (`Gatehouse.LoopState`) runs no step unless `gates: [loop_state_commits:
  :full]` (`coding-loop/FR-791`). A tracked `assets/package.json` with no
  `node_modules` refuses before any step and records nothing
  (`testing/FR-1839`). The run
  appends its verdict, red included, to `Gatehouse.Verdicts`; an
  `environment` end records none and exits 75.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Config, Gates, LoopState, Result, Verdicts}
  alias Gatehouse.HeavyRun.Remote

  @tempfail 75
  @lost 255
  # What git exports to a hook: each would point a step's git, or the
  # shadow's, at the commit's own repository and index.
  @git_env ~w(GIT_INDEX_FILE GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY)
  # The rest of it, which a repository a test makes, or its git, would take for its own; it goes once
  # `commit_tree/2` has read the author (`testing/FR-12280`).
  @hook_env ~w(GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_AUTHOR_DATE GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
               GIT_COMMITTER_DATE GIT_EDITOR GIT_REFLOG_ACTION GIT_CONFIG_PARAMETERS GIT_EXEC_PATH)
  @shadow_env "GATEHOUSE_COMMIT_SHADOW"

  @doc "Judges the staged tree `tree` with the precommit `config` and `opts` of `mix gatehouse.run`."
  @spec run(String.t(), keyword(), keyword()) :: :ok
  def run(tree, config, opts) do
    # ⚠️ git sets the index of the commit for its hook; a step's own git calls read the
    # checkout's index, and the tree is already written.
    for name <- @git_env, do: System.delete_env(name)
    root = Config.root()

    case Verdicts.fetch(root, tree, "precommit") do
      %{"status" => "ok"} ->
        Mix.shell().info("precommit: passed on tree #{String.slice(tree, 0, 12)}")

      %{} = red ->
        Mix.raise(
          "the recorded precommit verdict on this tree is red\n" <> Verdicts.describe(red)
        )

      nil ->
        cond do
          Gatehouse.Config.env(@shadow_env) -> in_shadow(root, tree, config, opts)
          loop_state(root, tree, config) == :ok -> :ok
          installed!(root) && on_check_host(root, tree, config) == :ok -> :ok
          true -> here(root, tree, config, opts)
        end
    end
  end

  # ⚠️ Records no verdict: the tree is not at fault, and a recorded red would refuse it after the install.
  defp installed!(root) do
    case Gatehouse.Packages.missing(root) do
      [] ->
        true

      missing ->
        Mix.raise(
          "precommit refused: #{Enum.join(missing, ", ")} in #{root} tracks package.json but has no " <>
            "node_modules; no step ran and no verdict is recorded; fix: " <>
            Enum.map_join(missing, " && ", &"npm ci --prefix #{&1}")
        )
    end
  end

  # `coding-loop/FR-791`: the orchestrator's tree that changes only loop
  # state runs no product step.
  defp loop_state(root, tree, config) do
    with "orchestrator" <- Config.env("GATEHOUSE_ACTOR"),
         false <- full_on_loop_state?(config),
         {:ok, changes} <- LoopState.only?(root, "HEAD^{tree}", tree) do
      reason = "loop state only: " <> LoopState.describe(changes)
      Verdicts.record(root, %{tree: tree, gate: "precommit", status: "ok", reason: reason})

      Mix.shell().info(
        "precommit: loop state only (#{LoopState.describe(changes)}); no product step runs"
      )
    else
      {:error, finding} ->
        Verdicts.record(root, %{
          tree: tree,
          gate: "precommit",
          status: "failed",
          failed: [%{step: "loop_state", finding: finding}]
        })

        Mix.raise("precommit: " <> finding)

      _ ->
        :full
    end
  end

  defp full_on_loop_state?(config) do
    gates = Keyword.get(config, :gates)
    Keyword.keyword?(gates) and Keyword.get(gates, :loop_state_commits) == :full
  end

  # `ci: [first: true]` (`testing/FR-1456`): the tree, as a commit on HEAD,
  # goes to the `ci:` seats first. The host's green records the pass with
  # its seat, its red records the red and refuses; no seat that started it,
  # or a connection lost after the start, leaves the gate here.
  defp on_check_host(root, tree, config) do
    with true <- Keyword.get(Keyword.get(config, :ci, []), :first, false) == true,
         [_ | _] = seats <- Remote.ci_seats(root) do
      short = String.slice(tree, 0, 12)

      case Remote.submit(seats, root, "precommit", ref: commit_tree(root, tree)) do
        {:ran, 0, seat} ->
          Verdicts.record(root, %{tree: tree, gate: "precommit", status: "ok", seat: seat.name})
          Mix.shell().info("precommit: passed on #{seat.name} for tree #{short}")

        {:ran, @lost, seat} ->
          local(short, ["#{seat.name}: lost the connection after the run started"])

        {:ran, status, seat} when status != 1 ->
          Mix.shell().error("precommit: no verdict on #{seat.name} (exit #{status})")
          exit({:shutdown, @tempfail})

        {:ran, status, seat} ->
          finding = "red on #{seat.name} (exit #{status}); its output is above"

          Verdicts.record(root, %{
            tree: tree,
            gate: "precommit",
            status: "failed",
            seat: seat.name,
            failed: [%{step: "precommit", finding: finding}]
          })

          Mix.raise("precommit is #{finding}")

        {:unavailable, reasons} ->
          local(short, reasons)
      end
    else
      _ -> :local
    end
  end

  defp local(short, reasons) do
    Mix.shell().info(
      "precommit: no check host ran tree #{short} (#{Enum.join(reasons, "; ")}); running it here"
    )

    :local
  end

  defp here(root, tree, config, opts) do
    if Gates.tree_hash(root) == tree,
      do: in_place(root, tree, config, opts),
      else: shadow(root, tree)
  end

  # ⚠️ The shadow's working tree hash can differ from its tree when `_build` is not
  # ignored, so it checks its HEAD's tree, and never shadows again: a shadow of a shadow
  # would start one more VM per level.
  defp in_shadow(root, tree, config, opts) do
    case git(root, ["rev-parse", "HEAD^{tree}"]) do
      {head, 0} ->
        if String.trim(head) == tree,
          do: in_place(root, tree, config, opts),
          else: shadow_differs(root, tree, String.trim(head))

      _ ->
        shadow_differs(root, tree, nil)
    end
  end

  defp in_place(root, tree, config, opts) do
    for name <- @hook_env, do: System.delete_env(name)
    me = self()
    collect = fn result -> send(me, {__MODULE__, result}) end
    on_result = Keyword.get(opts, :on_result, fn _ -> :ok end)

    opts =
      Keyword.put(opts, :on_result, fn result ->
        collect.(result)
        on_result.(result)
      end)

    try do
      Gates.main(:precommit, config, opts)
    rescue
      error in Mix.Error ->
        record_red(root, tree, drain([]))
        reraise error, __STACKTRACE__
    end

    # ⚠️ A green run keeps its verdict on the working tree hash, which in a shadow with an
    # unignored `_build` is not the staged tree.
    case Verdicts.fetch(root, tree, "precommit") do
      %{"status" => "ok"} -> :ok
      _ -> Gates.record_pass(root, tree)
    end
  end

  defp drain(results) do
    receive do
      {__MODULE__, result} -> drain([result | results])
    after
      0 -> Enum.reverse(results)
    end
  end

  defp record_red(root, tree, results) do
    failed =
      for %Result{status: status} = result <- results, status in [:failed, :blocked] do
        %{step: result.step.name, finding: finding(result)}
      end

    if failed != [] and Gates.graded?(results) do
      Verdicts.record(root, %{tree: tree, gate: "precommit", status: "failed", failed: failed})
    end
  end

  defp finding(%Result{message: message}) do
    case Mix.Tasks.Gatehouse.Run.findings(message) do
      [%{file: nil, message: text} | _] -> first_line(text)
      [%{file: file, line: nil, message: text} | _] -> "#{file}: #{first_line(text)}"
      [%{file: file, line: line, message: text} | _] -> "#{file}:#{line}: #{first_line(text)}"
      [] -> "no finding printed"
    end
  end

  defp first_line(text), do: text |> String.split("\n") |> hd()

  defp shadow(root, tree) do
    dir = Path.join(System.tmp_dir!(), "gatehouse-commit-" <> digest(root))
    commit = commit_tree(root, tree)
    :ok = checkout(root, dir, commit)

    Mix.shell().info(
      "precommit: the working tree is not the staged tree; judging the staged tree in the shadow worktree #{dir}"
    )

    env = shadow_env(root)

    {_, status} =
      System.cmd("mix", ["gatehouse.run", "precommit", "--tree", tree],
        cd: dir,
        env: env,
        into: IO.stream(:stdio, :line),
        stderr_to_stdout: true
      )

    cond do
      status == 0 -> :ok
      status == @tempfail -> exit({:shutdown, @tempfail})
      true -> Mix.raise("precommit failed on the staged tree in #{dir}")
    end
  end

  @doc false
  def snapshot(root, tree, id) do
    dir = Path.join(System.tmp_dir!(), "gatehouse-job-" <> id)
    commit = commit_tree(root, tree)
    {_, 0} = git(root, ["worktree", "add", "-q", "--detach", dir, commit])

    try do
      :ok = warm(root, dir)
      {resolve(dir), shadow_env(root)}
    rescue
      error ->
        git(root, ["worktree", "remove", "--force", dir])
        reraise error, __STACKTRACE__
    end
  end

  @doc "Gives the copy `dir` of the checkout `root` its `_build` and `deps`."
  @spec warm(Path.t(), Path.t()) :: :ok
  def warm(root, dir) do
    clone_build(root, dir)
    link_deps(root, dir)
    relink(root, dir)
  end

  defp shadow_env(root) do
    deps = Path.join(root, "deps")

    [
      {@shadow_env, "1"},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil},
      {"MIX_LOCKFILE", nil},
      {"MIX_EXS", nil}
    ] ++
      Enum.map(@git_env, &{&1, nil}) ++
      if(File.dir?(deps), do: [{"MIX_DEPS_PATH", resolve(deps)}], else: []) ++ kit(root)
  end

  # ⚠️ Exits 75 so the hook refuses the commit loudly.
  defp shadow_differs(root, tree, here) do
    Mix.shell().error(
      "precommit: the shadow worktree #{root} holds tree #{inspect(here)}, not the staged tree #{tree}; no verdict is recorded"
    )

    exit({:shutdown, @tempfail})
  end

  defp digest(root),
    do: :crypto.hash(:sha256, root) |> Base.encode16(case: :lower) |> binary_part(0, 12)

  defp commit_tree(root, tree) do
    parent =
      case git(root, ["rev-parse", "-q", "--verify", "HEAD"]) do
        {head, 0} -> ["-p", String.trim(head)]
        _ -> []
      end

    ident = [
      {"GIT_AUTHOR_NAME", System.get_env("GIT_AUTHOR_NAME") || "gatehouse"},
      {"GIT_AUTHOR_EMAIL", System.get_env("GIT_AUTHOR_EMAIL") || "gatehouse@localhost"},
      {"GIT_COMMITTER_NAME", System.get_env("GIT_COMMITTER_NAME") || "gatehouse"},
      {"GIT_COMMITTER_EMAIL", System.get_env("GIT_COMMITTER_EMAIL") || "gatehouse@localhost"}
    ]

    {commit, 0} = git(root, ["commit-tree", tree | parent] ++ ["-m", "commit gate"], ident)
    String.trim(commit)
  end

  defp checkout(root, dir, commit) do
    if File.exists?(Path.join(dir, ".git")) do
      {_, 0} = git(dir, ["checkout", "-q", "--detach", "-f", commit])
      {_, 0} = git(dir, ["clean", "-fdq"])
    else
      File.rm_rf!(dir)
      git(root, ["worktree", "prune"])
      {_, 0} = git(root, ["worktree", "add", "-q", "--detach", dir, commit])
      clone_build(root, dir)
    end

    link_deps(root, dir)
    relink(root, dir)
  end

  # A step that sets `MIX_DEPS_PATH` to its tree's own `deps/`, as
  # `boundary.packages` and `gettext` do for each package, reads the
  # checkout's dependencies through this link.
  defp link_deps(root, dir) do
    deps = Path.join(root, "deps")
    link = Path.join(dir, "deps")

    if match?({:ok, %{type: :symlink}}, File.lstat(link)), do: File.rm!(link)
    if File.dir?(deps) and not File.exists?(link), do: File.ln_s!(deps, link)
  end

  defp clone_build(root, dir) do
    build = Path.join(root, "_build")

    if File.dir?(build), do: Gatehouse.Clone.copy(build, Path.join(dir, "_build"))
  end

  # Mix links a dependency's priv/, include/ or src/ from _build by a
  # relative path (`testing/FR-1175`); each link that dangles in the shadow
  # points at the directory its twin in the checkout resolves to.
  defp relink(root, dir) do
    for link <- Path.wildcard(Path.join(dir, "_build/*/lib/*/*")),
        match?({:ok, %{type: :symlink}}, File.lstat(link)),
        not File.exists?(link),
        twin = Path.join(root, Path.relative_to(link, dir)),
        File.dir?(twin) do
      File.rm!(link)
      File.ln_s!(resolve(twin), link)
    end

    :ok
  end

  defp resolve(path) do
    {out, 0} = System.cmd("pwd", ["-P"], cd: path)
    String.trim(out)
  end

  defp kit(root) do
    with {dir, 0} <- git(root, ["rev-parse", "--path-format=absolute", "--git-dir"]),
         {:ok, text} <- File.read(Path.join(String.trim(dir), "lagrange-path")),
         [kit | _] <- String.split(text, "\n", trim: true),
         true <- File.dir?(kit) do
      [{"LAGRANGE_PATH", kit}]
    else
      _ -> []
    end
  end

  defp git(dir, args, env \\ []),
    do: System.cmd("git", args, cd: dir, env: env, stderr_to_stdout: true)
end
