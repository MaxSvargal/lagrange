defmodule Gatehouse.HotfixLand do
  @moduledoc """
  Lands the checked-out hotfix branch on a remote's `main` without the gates,
  as the owner's standing grant for hotfixes allows: merge the remote's main, judge the
  range with its generated files as main has them and rewrite those (`landing/FR-017`),
  compile, commit the regenerated Ash sections (`gates/FR-2000`), run the static steps on the merged tree (`gates/FR-1992`), run the tests the branch's diff reaches when asked, rehearse the loop
  when the `loop.rehearsal` step rejects the tree, check the tree's OpenSpec ids
  and statuses, then push fast-forward (`mix gatehouse.hotfix.land`,
  `landing/FR-008`). Every child `mix` runs in the task's `Mix.env()`.

  With branches named it lands them as one batch from a clean clone
  (`landing/FR-009`): on a detached `main` it merges each branch, a branch that
  conflicts skipped and named, formats, and runs the same checks once over all of them. A
  `main` that moved is merged and proved again, three times in all. A batch that
  is red is merged again one branch at a time, and the branch that turns it red is
  left out (`landing/FR-011`). A step without a verdict, for want of room or by a
  stop, ends the landing with 75 and makes no branch red (`landing/FR-014`). After the
  push `land: [prove: COMMAND]` is queued as a heavy run, not waited on.

  `land: [checks_after: [unless: GLOBS]]` lands a range that changed none of `GLOBS`
  before its slow checks (`landing/FR-015`): the tests it reaches run in front of the
  push, and the full proof of the landed `main` meets the rest.

  Every landing sets the hooks of the tree it works in and runs the commit hook's
  guards over the whole range it pushes (`landing/FR-010`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Config, Events, Gates, Githooks, Glob, Landing, MergeDrivers}
  alias Gatehouse.StaticCheck
  alias Gatehouse.Handback.Slot
  alias Gatehouse.MergeDrivers.Append
  alias Gatehouse.Tests.{Affected, Closure, Store}

  @switches [
    remote: :string,
    tests: :string,
    run_tests: :boolean,
    skip_tests: :boolean,
    dry_run: :boolean
  ]
  @steps ~w(clean fetch batch merge deps guards regenerate compile format ash_sections static openspec
            tests rehearse refetch tree_check push prove)a
  @batch ~w(batch deps format openspec prove)a
  @proofs ~w(deps guards regenerate compile format ash_sections static openspec)a
  # What a merge of other files cannot turn red.
  @by_file ~w(format ash_sections static)a
  # The slow checks a range without a held path lands before.
  @put_off ~w(ash_sections static openspec)a
  @tries 3
  @lost 75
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
    openspec: 20,
    guards: 21
  }
  @rehearsal_message "Rehearse the open changes on the hotfix's tree"
  @format_message "Format the landed files"
  @tail 30
  @shown 5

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
      skipped: [],
      apart: false,
      told: [],
      proved: nil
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

  defp walk([], ctx) do
    answer(ctx)
    finish(ctx)
  end

  defp walk([step | rest], ctx) do
    case step(step, ctx) do
      {:ok, line, ctx} ->
        say(line)
        walk(after_step(step, rest, ctx), ctx)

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

      {:lost, line, detail} ->
        say(line)
        say(tail(detail))
        {:error, @lost}

      {:error, line, detail} ->
        if step in [:tests | @proofs] and match?(%{apart: false, merged: [_, _ | _]}, ctx) do
          say(because(line, detail) <> "; merging one branch at a time")
          if detail != "", do: say(tail(detail))
          back(ctx.root, "HEAD")
          steps = Enum.drop_while(plan(ctx.opts), &(&1 != :batch))
          walk(steps, %{ctx | apart: true, merged: [], skipped: [], told: []})
        else
          answer(ctx)
          say(line)
          if detail != "", do: say(tail(detail))
          {:error, code(step)}
        end
    end
  end

  defp after_step(:merge, rest, ctx) do
    case held(ctx) do
      nil ->
        again(rest, ctx)

      {:held, path} ->
        say("checks: all in front of the push, for #{path}")
        again(rest, ctx)

      :free ->
        say("checks: #{Enum.join(@put_off, ", ")} after the push, no held path in the range")
        rest |> put_off() |> again(ctx)
    end
  end

  defp after_step(_step, rest, _ctx), do: rest

  # nil without the setting.
  defp held(ctx) do
    if after_push = Config.section(:land, ctx.root)[:checks_after] do
      globs = Keyword.fetch!(after_push, :unless)
      path = Enum.find(paths(ctx.root, ctx.old, "HEAD"), &Glob.match?(globs, &1))
      if path, do: {:held, path}, else: :free
    end
  end

  defp put_off(steps) do
    {proofs, rest} = Enum.split_while(steps -- [:tests | @put_off], &(&1 in @proofs))
    proofs ++ [:tests | rest]
  end

  # A main that moved under a proved HEAD costs only the proofs its merge can turn red: none when the
  # tree stays the same, and not the per-file ones when the two sides share no file and no root file,
  # which holds the rules of the checks, moved.
  defp again(rest, %{proved: {base, head}} = ctx) do
    theirs = paths(ctx.root, base, ctx.ref)

    cond do
      rev(ctx.root, "HEAD^{tree}") == rev(ctx.root, head <> "^{tree}") ->
        say("proved: the tree is the one proved before the merge")
        rest -- [:tests, :rehearse | @proofs]

      Enum.any?(theirs, &(Path.dirname(&1) == ".")) or
          theirs -- paths(ctx.root, base, head) != theirs ->
        rest

      true ->
        say("proved: the two sides share no file, so #{Enum.join(@by_file, ", ")} hold")
        rest -- @by_file
    end
  end

  defp again(rest, _ctx), do: rest

  defp paths(root, from, to) do
    {out, 0} = git(root, ["diff", "--name-only", "--no-renames", from, to])
    String.split(out, "\n", trim: true)
  end

  # A dry run's answer: one line per branch, a merged one with its own commits and the tests that cover them.
  defp answer(%{told: []}), do: :ok

  defp answer(ctx) do
    graph =
      if ctx.merged != [], do: quiet(fn -> Affected.graph(ctx.root, Store.default(ctx.root)) end)

    Enum.each(ctx.told, fn
      {line, nil} ->
        say(line)

      {line, ref} ->
        {out, 0} = git(ctx.root, ["diff", "--name-only", "--no-renames", ctx.old <> "..." <> ref])
        changed = String.split(out, "\n", trim: true)
        tests = for {test, _cause} <- Closure.affected_in(graph, changed, base: ctx.old), do: test
        say(line <> covering(tests))
    end)
  end

  defp covering([]), do: "; no test covers it"

  defp covering(tests) do
    {shown, more} = tests |> Enum.uniq() |> Enum.split(@shown)

    "; tests " <>
      Enum.join(shown, ", ") <> if(more == [], do: "", else: " and #{length(more)} more")
  end

  defp tell(ctx, line, ref \\ nil)

  defp tell(%{opts: %{dry_run: true}} = ctx, line, ref),
    do: %{ctx | told: ctx.told ++ [{line, ref}]}

  defp tell(ctx, line, _ref) do
    say(line)
    ctx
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
         {_, 0} <- git(ctx.root, ["checkout", "-q", "--detach", ctx.ref]),
         %{} = ctx <- Enum.reduce_while(found, ctx, &(&1 |> join(&2) |> joined())) do
      if ctx.merged == [],
        do: {:done, "batch: nothing to land", ctx},
        else: {:ok, "batch: #{length(ctx.merged)} merged, #{length(ctx.skipped)} skipped", ctx}
    else
      {:lost, _line, _detail} = lost -> lost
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
      {out, status} -> red(:deps, status, out)
    end
  end

  defp step(:regenerate, ctx) do
    case MergeDrivers.regenerate(ctx.root, ctx.old, mix_env([])) do
      :ok -> {:ok, "regenerate: generated files current on the merged tree", ctx}
      {:error, out} -> {:error, "regenerate: red", out}
      {:lost, out} -> lost(:regenerate, out)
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
      {out, status} -> red(:format, status, out)
    end
  end

  defp step(:openspec, ctx) do
    with true <- Mix.Task.get("gatehouse.openspec.check") != nil,
         {_out, 0} <- mix(ctx.root, ["gatehouse.openspec.check", "--base", ctx.old]) do
      {:ok, "openspec: green over the batch", ctx}
    else
      false -> {:ok, "openspec: no gatehouse.openspec.check task here", ctx}
      {out, status} -> red(:openspec, status, out)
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
      {out, status} -> red(:compile, status, out)
    end
  end

  defp step(:ash_sections, ctx) do
    case MergeDrivers.ash_sections(ctx.root, mix_env([])) do
      :ok -> {:ok, "ash_sections: current on the merged tree", ctx}
      {:error, out} -> {:error, "ash_sections: the regeneration failed", out}
      {:lost, out} -> lost(:ash_sections, out)
    end
  end

  defp step(:static, ctx) do
    case Landing.checks(ctx.root, ctx.old) do
      {:ok, []} ->
        {:ok, "static: green on the merged tree", ctx}

      {:ok, _base} ->
        {:ok, "static: only the reds #{short(ctx.old)} already has", ctx}

      {:error, found} ->
        {:error, "static: red on the merged tree", Enum.map_join(found, "\n", & &1.message)}

      {:lost, out} ->
        lost(:static, out)
    end
  end

  # The commit hook's own guards, over every commit of the range: a commit made without the hook meets them here.
  defp step(:guards, ctx) do
    case Landing.guards(ctx.root, ctx.old, mix_path(), mix_env([])) do
      :ok ->
        {:ok,
         "guards: #{commits(ctx.root, ctx.old, "HEAD")} commits pass the commit hook's guards",
         ctx}

      {:error, out} ->
        {:error, "guards: red over the range", out}

      {:lost, out} ->
        lost(:guards, out)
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
          {:moved, "NOT-FF: #{ctx.ref} moved to #{short(old)}, which HEAD lacks", moved(ctx, old)}
    end
  end

  defp step(:tree_check, ctx) do
    head = rev(ctx.root, "HEAD")

    with true <- Mix.Task.get("gatehouse.openspec.tree_check") != nil,
         {_out, 0} <- mix(ctx.root, ["gatehouse.openspec.tree_check", head, "--base", ctx.ref]) do
      {:ok, "tree_check: #{short(head)} green", ctx}
    else
      false -> {:ok, "tree_check: no gatehouse.openspec.tree_check task here", ctx}
      {out, status} -> red(:tree_check, status, out, "red on #{short(head)}")
    end
  end

  defp step(:push, ctx) do
    head = rev(ctx.root, "HEAD")

    case git(ctx.root, ["push", "--no-verify", ctx.remote, "HEAD:refs/heads/main"]) do
      {_out, 0} ->
        {:ok, Enum.join(["landed #{short(ctx.old)}..#{short(head)}" | ctx.merged], " "), ctx}

      {out, _status} ->
        with {:ok, old} when old != ctx.old <- fetch(ctx) do
          {:moved, "push: #{ctx.ref} moved to #{short(old)}", moved(ctx, old)}
        else
          _ -> {:error, "push: #{ctx.remote} refused HEAD:main", out}
        end
    end
  end

  defp moved(ctx, old), do: %{ctx | old: old, proved: {ctx.old, rev(ctx.root, "HEAD")}}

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
      Githooks.install(ctx.root)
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
    if held?(ctx.root, ref) do
      tell(ctx, "HELD #{branch}")
    else
      before = rev(ctx.root, "HEAD")

      with {:ok, _files} <- merge(ctx.root, ref, ["--no-ff"]),
           {:ok, ctx} <- proved(ctx) do
        own = if ctx.opts.dry_run, do: ": #{commits(ctx.root, ctx.old, ref)} commits", else: ""
        tell(%{ctx | merged: ctx.merged ++ [branch]}, "MERGED #{branch}#{own}", ref)
      else
        {:conflict, [], out} ->
          why = out |> String.split("\n", trim: true) |> List.last("no word of git")
          leave(ctx, branch, "RED #{branch}: merge: #{String.slice(why, 0, 200)}")

        {:conflict, files, _out} ->
          leave(ctx, branch, "CONFLICT #{branch}: #{Enum.join(files, ", ")}")

        {:lost, _line, _detail} = lost ->
          lost

        {:error, line, detail} ->
          back(ctx.root, before)
          leave(ctx, branch, "RED #{branch}: #{because(line, detail)}")
      end
    end
  end

  # The red step with the line of its output that names the failure, else its first line.
  defp because(line, detail) do
    lines = String.split(detail, "\n", trim: true)
    cause = Enum.find(lines, List.first(lines), &(&1 =~ ~r/error|failed/i))
    if cause, do: "#{line}: #{String.slice(cause, 0, 200)}", else: line
  end

  defp joined(%{} = ctx), do: {:cont, ctx}
  defp joined(lost), do: {:halt, lost}

  defp red(step, status, out, said \\ "red") do
    if StaticCheck.lost?(status), do: lost(step, out), else: {:error, "#{step}: #{said}", out}
  end

  defp lost(step, out),
    do: {:lost, "#{step}: no verdict, the host had no room or stopped it; run this again", out}

  defp back(root, rev) do
    {_, 0} = git(root, ["reset", "-q", "--hard", rev])
    {_, 0} = git(root, ["clean", "-fdq", "-e", "_build", "-e", "deps"])
  end

  defp leave(ctx, branch, line), do: tell(%{ctx | skipped: ctx.skipped ++ [branch]}, line)

  # The branch is an ancestor, or each of its commits is on main under another hash (`landing/FR-011`).
  defp held?(root, ref) do
    match?({_, 0}, git(root, ["merge-base", "--is-ancestor", ref, "HEAD"])) or
      case git(root, ["cherry", "HEAD", ref]) do
        {out, 0} when out != "" -> not (out =~ ~r/^\+/m)
        _ -> false
      end
  end

  defp proved(%{apart: false} = ctx), do: {:ok, ctx}

  defp proved(ctx) do
    steps =
      cond do
        held(ctx) == :free -> put_off(@proofs)
        ctx.opts.skip_tests -> @proofs
        true -> @proofs ++ [:tests]
      end

    Enum.reduce_while(steps, {:ok, ctx}, fn step, {:ok, ctx} ->
      case step(step, ctx) do
        {:ok, _line, ctx} -> {:cont, {:ok, ctx}}
        red -> {:halt, red}
      end
    end)
  end

  defp commits(root, from, to),
    do:
      root
      |> git(["rev-list", "--count", "--no-merges", from <> ".." <> to])
      |> elem(0)
      |> String.trim()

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
        since = quiet(fn -> Affected.since(graph, base) end) |> Enum.map(&elem(&1, 0))
        {:ok, Enum.uniq(Closure.unpassed_in(graph, Store.default(root), since) ++ extra)}

      unknown ->
        {:error, "tests: not a test file of this project: #{Enum.join(unknown, ", ")}"}
    end
  end

  defp tests(ctx, files) do
    case Landing.tests(ctx.root, ctx.old, files, mix_path()) do
      {:ok, []} ->
        {:ok, "tests: #{length(files)} files green", ctx}

      {:ok, base} ->
        {:ok, "tests: only #{length(base)} failures #{short(ctx.old)} already has", ctx}

      {:error, out} ->
        {:error, "tests: red over #{length(files)} files", out}

      {:lost, out} ->
        lost(:tests, out)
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
      {out, status} -> red(:rehearse, status, out, "`mix lagrange.loop rehearse --stale` failed")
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
    System.cmd(mix_path(), args, cd: root, env: mix_env(env), stderr_to_stdout: true)
  end

  defp mix_path, do: Config.override(:mix) || System.find_executable("mix") || "mix"

  defp mix_env(env), do: [{"MIX_ENV", Atom.to_string(Mix.env())} | env]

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
