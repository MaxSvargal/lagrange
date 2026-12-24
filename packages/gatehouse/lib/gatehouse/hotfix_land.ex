defmodule Gatehouse.HotfixLand do
  @moduledoc """
  Lands the checked-out hotfix branch on a remote's `main` without the gates,
  as the owner's standing grant for hotfixes allows: merge the remote's main,
  compile, commit the regenerated Ash sections (`gates/FR-2000`), run the static steps on the merged tree (`gates/FR-1992`), run the tests the branch's diff reaches when asked, rehearse the loop
  when the `loop.rehearsal` step rejects the tree, check the tree's OpenSpec ids
  and statuses, then push fast-forward (`mix gatehouse.hotfix.land`,
  `landing/FR-008`). Every child `mix` runs in the task's `Mix.env()`.

  With branches named it lands them as one batch from a clean clone
  (`landing/FR-009`): on a detached `main` it merges each branch, a branch that
  conflicts skipped and named, rewrites the `merge=regenerate` files by their
  `merge_writers:`, formats, and runs the same checks once over all of them. A
  `main` that moved is merged and proved again, three times in all. After the
  push `land: [prove: COMMAND]` is queued as a heavy run, not waited on.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Config, Events, Gates, Githooks, MergeDrivers}
  alias Gatehouse.Handback.Slot
  alias Gatehouse.MergeDrivers.Append
  alias Gatehouse.Tests.{Affected, Store}

  @switches [
    remote: :string,
    tests: :string,
    run_tests: :boolean,
    skip_tests: :boolean,
    dry_run: :boolean
  ]
  @steps ~w(clean fetch batch merge deps regenerate compile format ash_sections static openspec tests
            rehearse refetch tree_check push prove)a
  @batch ~w(batch deps regenerate format openspec prove)a
  @tries 3
  @codes %{
    clean: 3,
    fetch: 7,
    merge: 9,
    compile: 10,
    static: 16,
    ash_sections: 17,
    refetch: 11,
    tests: 12,
    rehearse: 13,
    push: 14,
    tree_check: 15,
    batch: 9,
    deps: 18,
    regenerate: 17,
    format: 19,
    openspec: 20
  }
  @rehearsal_message "Rehearse the open changes on the hotfix's tree"
  @format_message "Format the landed files"
  @tail 30

  @type opts :: %{
          optional(:branches) => [String.t()],
          remote: String.t() | nil,
          tests: [String.t()],
          skip_tests: boolean(),
          dry_run: boolean()
        }

  @doc "The options `argv` names, or `{:error, usage}`."
  @spec parse([String.t()]) :: {:ok, opts()} | {:error, String.t()}
  def parse(argv) do
    case OptionParser.parse(argv, strict: @switches) do
      {opts, branches, []} ->
        if "main" in branches, do: {:error, usage()}, else: batch(opts, branches)

      _other ->
        {:error, usage()}
    end
  end

  defp batch(opts, []), do: options(opts)

  defp batch(opts, branches) do
    with {:ok, opts} <- options(opts), do: {:ok, Map.put(opts, :branches, Enum.uniq(branches))}
  end

  defp options(opts) do
    tests = String.split(opts[:tests] || "", ",", trim: true)

    run_tests = opts[:run_tests] == true or tests != []

    if opts[:skip_tests] && run_tests do
      {:error,
       "--skip-tests and --tests or --run-tests contradict each other; pass one\n" <> usage()}
    else
      {:ok,
       %{
         remote: opts[:remote],
         tests: tests,
         skip_tests: not run_tests,
         dry_run: opts[:dry_run] == true
       }}
    end
  end

  defp usage,
    do:
      "usage: mix gatehouse.hotfix.land [BRANCH...] [--remote REMOTE] [--run-tests] [--tests FILE,...] [--skip-tests] [--dry-run]"

  @doc "The steps a landing under `opts` runs, in order."
  @spec plan(opts()) :: [atom()]
  def plan(opts) do
    @steps
    |> Enum.reject(&(&1 == :tests and opts.skip_tests))
    |> Enum.reject(&(&1 in [:push, :prove] and opts.dry_run))
    |> Enum.reject(&(&1 in @batch and not batch?(opts)))
  end

  defp batch?(opts), do: Map.has_key?(opts, :branches)

  @doc "The exit status a failed `step` ends the landing with."
  @spec code(atom()) :: pos_integer()
  def code(step), do: Map.fetch!(@codes, step)

  @doc """
  The remote a landing from `root` pushes to when `--remote` names none: the
  `deploy_remote` of `ops/host.exs`, else the remote `main` tracks, else
  `origin`.
  """
  @spec default_remote(Path.t()) :: String.t()
  def default_remote(root), do: deploy_remote(root) || upstream(root) || "origin"

  defp deploy_remote(root) do
    with {:ok, text} <- File.read(Path.join(root, "ops/host.exs")),
         {:ok, {:%{}, _meta, pairs}} <- Code.string_to_quoted(text) do
      Enum.find_value(pairs, fn
        {:deploy_remote, remote} when is_binary(remote) and remote != "" -> remote
        _pair -> nil
      end)
    else
      _ -> nil
    end
  end

  defp upstream(root) do
    case git(root, ["config", "--get", "branch.main.remote"]) do
      {remote, 0} when remote not in ["", ".\n"] -> String.trim(remote)
      _ -> nil
    end
  end

  @doc "Whether `ref` is an ancestor of HEAD at `root`, so pushing HEAD over it is a fast-forward."
  @spec fast_forward?(Path.t(), String.t()) :: boolean()
  def fast_forward?(root, ref),
    do: match?({_, 0}, git(root, ["merge-base", "--is-ancestor", ref, "HEAD"]))

  @doc """
  Runs the landing of `root` under `opts`, one line per step: `:ok`, or
  `{:error, status}` with the status of the step that stopped it.
  """
  @spec run(Path.t(), opts()) :: :ok | {:error, pos_integer()}
  def run(root, opts) do
    remote = opts.remote || default_remote(root)

    ctx = %{
      root: root,
      remote: remote,
      ref: remote <> "/main",
      opts: opts,
      old: nil,
      tries: @tries,
      merged: [],
      skipped: []
    }

    if batch?(opts), do: alone(root, fn -> walk(plan(opts), ctx) end), else: walk(plan(opts), ctx)
  end

  # One batch at a time per repository: its worktrees share the lock.
  defp alone(root, fun) do
    {dir, 0} = git(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"])
    lock = Path.join([String.trim(dir), "gatehouse", "landing.lock"])
    File.mkdir_p!(Path.dirname(lock))

    case Slot.lock(lock) do
      :ok ->
        try do
          fun.()
        after
          File.rm(lock)
        end

      :busy ->
        say("lock: another landing holds #{lock}; run this again")
        {:error, 4}
    end
  end

  defp walk([], ctx), do: finish(ctx)

  defp walk([step | rest], ctx) do
    case step(step, ctx) do
      {:ok, line, ctx} ->
        say(line)
        walk(rest, ctx)

      {:done, line, ctx} ->
        say(line)
        walk([], ctx)

      {:moved, line, %{tries: tries} = ctx} when tries > 1 ->
        say(line <> "; merging it")
        steps = Enum.drop_while(plan(ctx.opts), &(&1 != :merge))
        walk(steps, %{ctx | tries: tries - 1})

      {:moved, line, _ctx} ->
        say(line <> "; run this again")
        {:error, code(step)}

      {:error, line, detail} ->
        say(line)
        if detail != "", do: say(tail(detail))
        {:error, code(step)}
    end
  end

  # What landed is on main; the status says a branch stayed out.
  defp finish(%{skipped: [_ | _]}), do: {:error, code(:batch)}

  defp finish(%{opts: %{dry_run: true}} = ctx) do
    say("dry-run: HEAD #{short(rev(ctx.root, "HEAD"))} would land on #{ctx.ref}; nothing pushed")
  end

  defp finish(_ctx), do: :ok

  defp step(:clean, ctx) do
    with {:ok, branch} <- if(batch?(ctx.opts), do: {:ok, "batch"}, else: branch(ctx.root)),
         [] <- dirty(ctx.root) do
      {:ok, "clean: #{branch}", ctx}
    else
      {:error, why} ->
        {:error, "clean: " <> why, ""}

      paths ->
        {:error, "clean: the tree holds uncommitted work; commit or remove it",
         Enum.join(paths, "\n")}
    end
  end

  defp step(:fetch, ctx) do
    with {:ok, old} <- fetch(ctx),
         do: {:ok, "fetch: #{ctx.ref} at #{short(old)}", %{ctx | old: old}}
  end

  defp step(:batch, ctx) do
    found = for branch <- ctx.opts.branches, do: {branch, source(ctx, branch)}

    with [] <- for({branch, nil} <- found, do: branch),
         {_, 0} <- git(ctx.root, ["checkout", "-q", "--detach", ctx.ref]) do
      ctx = Enum.reduce(found, ctx, &join/2)

      if ctx.merged == [],
        do: {:done, "batch: nothing to land", ctx},
        else: {:ok, "batch: #{length(ctx.merged)} merged, #{length(ctx.skipped)} skipped", ctx}
    else
      [_ | _] = names -> {:error, "batch: no such branch: #{Enum.join(names, ", ")}", ""}
      {out, _status} -> {:error, "batch: #{ctx.ref} did not check out", out}
    end
  end

  defp step(:merge, ctx) do
    if fast_forward?(ctx.root, ctx.ref) do
      {:ok, "merge: HEAD holds #{ctx.ref}", ctx}
    else
      case merge(ctx.root, ctx.ref) do
        {:ok, files} ->
          union = if files == [], do: "", else: ", #{Enum.join(files, ", ")} by union"
          head = short(rev(ctx.root, "HEAD"))
          {:ok, "merge: #{ctx.ref} merged#{union}, HEAD at #{head}", ctx}

        {:conflict, files, out} ->
          {:error, conflict(files, ctx.ref), out}
      end
    end
  end

  defp step(:deps, ctx) do
    case mix(ctx.root, ["deps.get", "--check-locked"]) do
      {_out, 0} -> {:ok, "deps: at the merged lock", ctx}
      {out, _status} -> {:error, "deps: red", out}
    end
  end

  defp step(:regenerate, ctx) do
    case MergeDrivers.regenerate(ctx.root, ctx.old, [{"MIX_ENV", Atom.to_string(Mix.env())}]) do
      :ok -> {:ok, "regenerate: generated files current on the merged tree", ctx}
      {:error, out} -> {:error, "regenerate: red", out}
    end
  end

  defp step(:format, ctx) do
    commit = ["-c", "core.hooksPath=/dev/null", "commit", "-q", "-a", "-m", @format_message]

    with {_out, 0} <- mix(ctx.root, ["format"]),
         false <- match?({_, 0}, git(ctx.root, ["diff", "--quiet"])),
         {_out, 0} <- git(ctx.root, commit) do
      {:ok, "format: committed as `#{@format_message}`", ctx}
    else
      true -> {:ok, "format: nothing to format", ctx}
      {out, _status} -> {:error, "format: red", out}
    end
  end

  defp step(:openspec, ctx) do
    with true <- Mix.Task.get("gatehouse.openspec.check") != nil,
         {_out, 0} <- mix(ctx.root, ["gatehouse.openspec.check", "--base", ctx.old]) do
      {:ok, "openspec: green over the batch", ctx}
    else
      false -> {:ok, "openspec: no gatehouse.openspec.check task here", ctx}
      {out, _status} -> {:error, "openspec: red", out}
    end
  end

  defp step(:prove, ctx) do
    with [_ | _] = command <- Config.section(:land, ctx.root)[:prove],
         flags = ["--branch", "main", "--sha", rev(ctx.root, "HEAD"), "--repo", ctx.root],
         {out, 0} <- mix(ctx.root, ["gatehouse.heavy", "enqueue"] ++ flags ++ ["--" | command]) do
      {:ok, "prove: queued #{Enum.join(command, " ")}, not waited on: #{tail(out, 1)}", ctx}
    else
      nil -> {:ok, "prove: no land: [prove:] command", ctx}
      {out, _status} -> {:ok, "prove: not queued, main stays landed: #{tail(out, 1)}", ctx}
    end
  end

  defp step(:compile, ctx) do
    case mix(ctx.root, ["compile", "--warnings-as-errors"]) do
      {_out, 0} -> {:ok, "compile: ok", ctx}
      {out, _status} -> {:error, "compile: red", out}
    end
  end

  defp step(:ash_sections, ctx) do
    env = [{"MIX_ENV", Atom.to_string(Mix.env())}]

    case Gatehouse.MergeDrivers.ash_sections(ctx.root, env) do
      :ok -> {:ok, "ash_sections: current on the merged tree", ctx}
      {:error, out} -> {:error, "ash_sections: the regeneration failed", out}
    end
  end

  defp step(:static, ctx) do
    case Gatehouse.Landing.checks(ctx.root, ctx.old) do
      {:ok, []} ->
        {:ok, "static: green on the merged tree", ctx}

      {:ok, _base} ->
        {:ok, "static: only the reds #{short(ctx.old)} already has", ctx}

      {:error, found} ->
        {:error, "static: red on the merged tree", Enum.map_join(found, "\n", & &1.message)}
    end
  end

  defp step(:tests, ctx) do
    base = String.trim(elem(git(ctx.root, ["merge-base", "HEAD", ctx.ref]), 0))

    case selection(ctx.root, base, ctx.opts.tests) do
      {:ok, []} -> {:ok, "tests: no test file covers the diff from #{short(base)}", ctx}
      {:ok, files} -> tests(ctx, files)
      {:error, line} -> {:error, line, ""}
    end
  end

  defp step(:rehearse, ctx) do
    case rehearsal(ctx) do
      {:no, why} -> {:ok, "rehearse: " <> why, ctx}
      :yes -> rehearse(ctx)
    end
  end

  defp step(:refetch, ctx) do
    with {:ok, old} <- fetch(ctx) do
      if fast_forward?(ctx.root, ctx.ref),
        do: {:ok, "fast-forward: HEAD holds #{ctx.ref} at #{short(old)}", %{ctx | old: old}},
        else:
          {:moved, "NOT-FF: #{ctx.ref} moved to #{short(old)}, which HEAD lacks",
           %{ctx | old: old}}
    end
  end

  defp step(:tree_check, ctx) do
    head = rev(ctx.root, "HEAD")

    with true <- Mix.Task.get("gatehouse.openspec.tree_check") != nil,
         {_out, 0} <- mix(ctx.root, ["gatehouse.openspec.tree_check", head, "--base", ctx.ref]) do
      {:ok, "tree_check: #{short(head)} green", ctx}
    else
      false -> {:ok, "tree_check: no gatehouse.openspec.tree_check task here", ctx}
      {out, _status} -> {:error, "tree_check: red on #{short(head)}", out}
    end
  end

  defp step(:push, ctx) do
    head = rev(ctx.root, "HEAD")

    case git(ctx.root, ["push", "--no-verify", ctx.remote, "HEAD:refs/heads/main"]) do
      {_out, 0} ->
        {:ok, Enum.join(["landed #{short(ctx.old)}..#{short(head)}" | ctx.merged], " "), ctx}

      {out, _status} ->
        with {:ok, old} when old != ctx.old <- fetch(ctx) do
          {:moved, "push: #{ctx.ref} moved to #{short(old)}", %{ctx | old: old}}
        else
          _ -> {:error, "push: #{ctx.remote} refused HEAD:main", out}
        end
    end
  end

  defp branch(root) do
    case git(root, ["symbolic-ref", "--short", "-q", "HEAD"]) do
      {"main\n", 0} -> {:error, "HEAD is main; check out the hotfix branch"}
      {name, 0} -> {:ok, String.trim(name)}
      _detached -> {:error, "HEAD is detached; check out the hotfix branch"}
    end
  end

  defp dirty(root) do
    {out, 0} = git(root, ["status", "--porcelain"])

    out
    |> String.split("\n", trim: true)
    |> Enum.reject(&build_dir?/1)
  end

  defp build_dir?("?? " <> path), do: Enum.any?(Path.split(path), &(&1 in ["_build", "deps"]))
  defp build_dir?(_line), do: false

  defp fetch(ctx) do
    branches = if batch?(ctx.opts), do: "*", else: "main"
    refspec = "+refs/heads/#{branches}:refs/remotes/#{ctx.remote}/#{branches}"

    with {_out, 0} <- git(ctx.root, ["fetch", "-q", "--prune", ctx.remote, refspec]),
         :ok <- Githooks.merge_drivers(ctx.root) do
      {:ok, rev(ctx.root, ctx.ref)}
    else
      {:error, names} -> missing(ctx.root, names)
      {out, _status} -> {:error, "fetch: #{ctx.remote} main failed", out}
    end
  end

  defp missing(root, names) do
    for name <- names,
        do:
          Events.append(root, "merge_driver_missing", %{
            "driver" => name,
            "clone" => Path.basename(root)
          })

    {:error,
     "fetch: no merge before #{root} runs the merge driver #{Enum.join(names, ", ")}; " <>
       "make its git config writable and run this again", ""}
  end

  # The remote's branch, else the ref as named here.
  defp source(ctx, branch) do
    Enum.find([ctx.remote <> "/" <> branch, branch], fn ref ->
      match?({_, 0}, git(ctx.root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]))
    end)
  end

  defp join({branch, ref}, ctx) do
    if match?({_, 0}, git(ctx.root, ["merge-base", "--is-ancestor", ref, "HEAD"])) do
      say("HELD #{branch}")
      ctx
    else
      case merge(ctx.root, ref, ["--no-ff"]) do
        {:ok, _files} ->
          say("MERGED #{branch}")
          %{ctx | merged: ctx.merged ++ [branch]}

        {:conflict, files, _out} ->
          say("CONFLICT #{branch}: #{Enum.join(files, ", ")}")
          %{ctx | skipped: ctx.skipped ++ [branch]}
      end
    end
  end

  defp merge(root, ref, flags \\ []) do
    merge = ["-c", "core.hooksPath=/dev/null", "merge", "-q", "--no-edit"] ++ flags

    with {out, status} when status != 0 <- git(root, merge ++ [ref]),
         {:conflict, files} <- Append.resolve(root) do
      git(root, ["merge", "--abort"])
      {:conflict, files, out}
    else
      {:ok, files} -> {:ok, files}
      {_out, 0} -> {:ok, []}
    end
  end

  defp conflict([], ref), do: "merge: #{ref} did not merge; merge aborted"

  defp conflict(files, ref),
    do: "merge: #{ref} conflicts in #{Enum.join(files, ", ")}; merge aborted"

  defp selection(root, base, extra) do
    graph = quiet(fn -> Affected.graph(root, Store.default(root)) end)

    case extra -- graph.tests do
      [] ->
        since = quiet(fn -> Affected.since(graph, base) end)
        {:ok, Enum.uniq(Enum.map(since, &elem(&1, 0)) ++ extra)}

      unknown ->
        {:error, "tests: not a test file of this project: #{Enum.join(unknown, ", ")}"}
    end
  end

  defp tests(ctx, files) do
    case mix(ctx.root, ["gatehouse.affected", "--files", Enum.join(files, ",")]) do
      {_out, 0} -> {:ok, "tests: #{length(files)} files green", ctx}
      {out, _status} -> {:error, "tests: red over #{length(files)} files", out}
    end
  end

  # The rule is the `loop.rehearsal` gate step's own verdict over the diff from the remote's main.
  # Mix runs a dependency's task before the project compiles, so the project's own modules (a
  # product's `gates:` module among them), which the compile step built in a child process, are
  # put on the code path first.
  defp rehearsal(ctx) do
    if Mix.Project.get() && Mix.Project.config()[:app],
      do: Code.prepend_path(Mix.Project.compile_path())

    step =
      Mix.Task.get("lagrange.loop") &&
        [:precommit, :prepush]
        |> Enum.flat_map(&Gates.steps/1)
        |> Enum.find(&(&1.name == "loop.rehearsal"))

    case step do
      nil ->
        {:no, "no lagrange.loop task or loop.rehearsal step here"}

      step ->
        case quiet(fn -> Base.with_ref(ctx.ref, fn -> step.run.(["--scope", "all"]) end) end) do
          {:error, _message} -> :yes
          _passed -> {:no, "the loop.rehearsal step passes"}
        end
    end
  end

  defp rehearse(ctx) do
    env = [{"GATEHOUSE_BASE", ctx.ref}]

    case mix(ctx.root, ["lagrange.loop", "rehearse", "--stale"], env) do
      {_out, 0} -> commit_records(ctx)
      {out, _status} -> {:error, "rehearse: `mix lagrange.loop rehearse --stale` failed", out}
    end
  end

  defp commit_records(ctx) do
    {out, 0} = git(ctx.root, ["status", "--porcelain", "--untracked-files=all"])

    records =
      for line <- String.split(out, "\n", trim: true),
          path = String.slice(line, 3..-1//1),
          Path.basename(path) == "rehearsal.txt",
          do: path

    message = ["-c", "core.hooksPath=/dev/null", "commit", "-q", "--no-verify"]

    with [_ | _] <- records,
         {_, 0} <- git(ctx.root, ["add", "--" | records]),
         {_, 0} <- git(ctx.root, message ++ ["-m", @rehearsal_message, "--" | records]) do
      {:ok, "rehearse: #{length(records)} records at #{short(rev(ctx.root, "HEAD"))}", ctx}
    else
      [] -> {:ok, "rehearse: no record changed", ctx}
      {out, _status} -> {:error, "rehearse: the records did not commit", out}
    end
  end

  defp quiet(fun) do
    shell = Mix.shell()
    Mix.shell(Mix.Shell.Quiet)

    try do
      fun.()
    after
      Mix.shell(shell)
    end
  end

  defp mix(root, args, env \\ []) do
    mix = Config.override(:mix) || System.find_executable("mix") || "mix"
    env = [{"MIX_ENV", Atom.to_string(Mix.env())} | env]
    System.cmd(mix, args, cd: root, env: env, stderr_to_stdout: true)
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp rev(root, ref), do: root |> git(["rev-parse", ref]) |> elem(0) |> String.trim()

  defp short(sha), do: String.slice(sha || "", 0, 10)

  defp tail(text, lines \\ @tail),
    do: text |> String.split("\n", trim: true) |> Enum.take(-lines) |> Enum.join("\n")

  defp say(line) do
    Mix.shell().info(line)
    :ok
  end
end
