defmodule Gatehouse.HotfixLand do
  @moduledoc """
  Lands the checked-out hotfix branch on a remote's `main` without the gates,
  as the owner's standing grant for hotfixes allows: merge the remote's main,
  compile, commit the regenerated Ash sections (`gates/FR-2000`), run the static steps on the merged tree (`gates/FR-1992`), run the tests the branch's diff reaches when asked, rehearse the loop
  when the `loop.rehearsal` step rejects the tree, check the tree's OpenSpec ids
  and statuses, then push fast-forward (`mix gatehouse.hotfix.land`,
  `landing/FR-008`). Every child `mix` runs in the task's `Mix.env()`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Config, Gates}
  alias Gatehouse.MergeDrivers.Append
  alias Gatehouse.Tests.{Affected, Store}

  @switches [
    remote: :string,
    tests: :string,
    run_tests: :boolean,
    skip_tests: :boolean,
    dry_run: :boolean
  ]
  @steps ~w(clean fetch merge compile ash_sections static tests rehearse refetch tree_check push)a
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
    tree_check: 15
  }
  @rehearsal_message "Rehearse the open changes on the hotfix's tree"
  @tail 30

  @type opts :: %{
          remote: String.t() | nil,
          tests: [String.t()],
          skip_tests: boolean(),
          dry_run: boolean()
        }

  @doc "The options `argv` names, or `{:error, usage}`."
  @spec parse([String.t()]) :: {:ok, opts()} | {:error, String.t()}
  def parse(argv) do
    case OptionParser.parse(argv, strict: @switches) do
      {opts, [], []} -> options(opts)
      _other -> {:error, usage()}
    end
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
      "usage: mix gatehouse.hotfix.land [--remote REMOTE] [--run-tests] [--tests FILE,...] [--skip-tests] [--dry-run]"

  @doc "The steps a landing under `opts` runs, in order."
  @spec plan(opts()) :: [atom()]
  def plan(opts) do
    @steps
    |> Enum.reject(&(&1 == :tests and opts.skip_tests))
    |> Enum.reject(&(&1 == :push and opts.dry_run))
  end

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
    ctx = %{root: root, remote: remote, ref: remote <> "/main", opts: opts, old: nil}

    opts
    |> plan()
    |> Enum.reduce_while(ctx, &run_step/2)
    |> finish()
  end

  defp run_step(step, ctx) do
    case step(step, ctx) do
      {:ok, line, ctx} ->
        say(line)
        {:cont, ctx}

      {:error, line, detail} ->
        say(line)
        if detail != "", do: say(tail(detail))
        {:halt, {:error, code(step)}}
    end
  end

  defp finish({:error, _status} = error), do: error

  defp finish(%{opts: %{dry_run: true}} = ctx) do
    say("dry-run: HEAD #{short(rev(ctx.root, "HEAD"))} would land on #{ctx.ref}; nothing pushed")
  end

  defp finish(_ctx), do: :ok

  defp step(:clean, ctx) do
    with {:ok, branch} <- branch(ctx.root),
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

  defp step(:merge, ctx) do
    if fast_forward?(ctx.root, ctx.ref),
      do: {:ok, "merge: HEAD holds #{ctx.ref}", ctx},
      else: merge(ctx)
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
          {:error, "NOT-FF: #{ctx.ref} moved to #{short(old)}, which HEAD lacks; run this again",
           ""}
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
      {_out, 0} -> {:ok, "landed #{short(ctx.old)}..#{short(head)}", ctx}
      {out, _status} -> {:error, "push: #{ctx.remote} refused HEAD:main", out}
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
    refspec = "+refs/heads/main:refs/remotes/#{ctx.ref}"

    case git(ctx.root, ["fetch", "-q", ctx.remote, refspec]) do
      {_out, 0} -> {:ok, rev(ctx.root, ctx.ref)}
      {out, _status} -> {:error, "fetch: #{ctx.remote} main failed", out}
    end
  end

  defp merge(ctx) do
    case git(ctx.root, ["-c", "core.hooksPath=/dev/null", "merge", "-q", "--no-edit", ctx.ref]) do
      {_out, 0} ->
        {:ok, "merge: #{ctx.ref} merged, HEAD at #{short(rev(ctx.root, "HEAD"))}", ctx}

      {out, _status} ->
        case Append.resolve(ctx.root) do
          {:ok, files} ->
            head = short(rev(ctx.root, "HEAD"))

            {:ok, "merge: #{ctx.ref} merged, #{Enum.join(files, ", ")} by union, HEAD at #{head}",
             ctx}

          {:conflict, files} ->
            git(ctx.root, ["merge", "--abort"])
            {:error, conflict(files, ctx.ref), out}
        end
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

  defp tail(text),
    do: text |> String.split("\n", trim: true) |> Enum.take(-@tail) |> Enum.join("\n")

  defp say(line) do
    Mix.shell().info(line)
    :ok
  end
end
