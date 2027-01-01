defmodule Ops.Ship do
  @moduledoc """
  The ship queue (`coding-loop/FR-256`): each branch, in the order given,
  lands on `main` the moment it alone merges onto the current `origin/main`
  with the repository's merge drivers and compiles: no heavy check runs
  before a landing. In a throwaway detached tree on the fetched
  `origin/main` it merges the branch, fetches deps after a lock change and runs
  `mix compile`; the commit hook's two guards judge the range as an agent's work
  (`landing/FR-012`) with the generated files as main has them, and their writers
  rewrite those (`landing/FR-017`); when the branch changes a project's migrations
  (`priv/repo/*migrations/`), that project's test helper builds their
  chain on a scratch database (`mix test --exclude test`, the test kit's
  template build) and a red names the migration it broke at
  (`coding-loop/FR-10242`); it commits the regenerated Ash sections
  (`gates/FR-2000`), then the static steps (`gates/FR-1992`) and the check of the
  tree's OpenSpec ids and statuses (`testing/FR-1403`); a green
  head is pushed to `main` alone, past the push hook (`coding-loop/FR-256`), leased on the main it
  was built on, confirmed by `ls-remote` and, with a log path, logged. A
  lease that fails because `main` moved builds the branch once more on the
  new main. A branch still conflicted after the drivers and the union of
  append-only conflicts (`Gatehouse.MergeDrivers.Append`) is left for one
  agent, a red one stays where it is, and the next branch goes on. Once a
  branch landed, the whole prepush of the last head is queued on the
  heavy-run queue and not waited on: a red there is fixed forward or ejects
  its culprit (`coding-loop/FR-1586`). It
  starts no real agent turn (`coding-loop/FR-1972`) and never changes the
  caller's checkout.
  """

  alias Gatehouse.Githooks
  alias Gatehouse.MergeDrivers
  alias Gatehouse.MergeDrivers.Append
  alias Gatehouse.OpenSpec.{LaneNew, Tasks}
  alias Gatehouse.StaticCheck
  alias Ops.Land
  alias Ops.Land.Queue

  @migration ~r{[\w./-]*priv/repo/\w*migrations/\d+_\w+\.exs}

  @type report :: %{
          landed: [{String.t(), String.t()}],
          conflicted: [{String.t(), [String.t()]}],
          red: [{String.t(), String.t()}],
          lost: [{String.t(), String.t()}],
          full: String.t() | nil,
          doubled: [{String.t(), [String.t()]}]
        }

  @doc """
  Ships `branches` from checkout `root`. Options: `:log` (a decisions TSV,
  one row per landed branch), `:mix` (the executable, default `mix`), `:env`
  (extra environment for every step), `:dir` (the throwaway tree, default
  `<repo>-wt/ship`) and `:enqueue` (the heavy-run queue, default
  `Ops.Land.Queue.enqueue/5`).
  """
  @spec run(Path.t(), [String.t()], keyword()) :: {:ok, report()} | {:error, String.t()}
  def run(root, branches, opts \\ []) do
    mix = opts[:mix] || "mix"

    ctx = %{
      root: root,
      env: Land.env(opts),
      mix: mix,
      log: opts[:log],
      dir: Path.expand(opts[:dir] || LaneNew.default_dir(root, "ship")),
      enqueue: opts[:enqueue] || (&Queue.enqueue(&1, &2, &3, mix, &4))
    }

    with :ok <- fetch(ctx),
         :ok <- known(root, branches) do
      empty = %{landed: [], conflicted: [], red: [], lost: [], full: nil, doubled: []}
      report = Enum.reduce(branches, empty, &ship(ctx, &1, &2))
      remove(ctx)
      {:ok, %{report | full: full(ctx, report.landed)}}
    end
  end

  @doc "The report as the lines a person reads."
  @spec format(report()) :: String.t()
  def format(report) do
    landed = for {branch, sha} <- report.landed, do: "landed: #{branch} at #{sha}"
    red = for {branch, why} <- report.red, do: "red: #{branch}\n" <> indent(why)

    lost =
      for {branch, why} <- report.lost,
          do: "no verdict: #{branch}, run `mix lagrange.ship #{branch}` again\n" <> indent(why)

    conflicted =
      case report.conflicted do
        [] ->
          []

        list ->
          names = Enum.map_join(list, " ", &elem(&1, 0))

          [
            "conflicted, for one agent: merge origin/main into each branch, resolve, commit, " <>
              "then `mix lagrange.ship #{names}`"
          ] ++
            for({branch, paths} <- list, do: "  #{branch}: #{Enum.join(paths, ", ")}")
      end

    full =
      case report.full do
        nil -> []
        "error: " <> _ = error -> ["full suite not queued, " <> error]
        id -> ["full suite queued as heavy run #{id}, not waited on; a red is fixed forward"]
      end

    doubled =
      for {branch, tasks} <- report.doubled,
          do:
            "doubled: #{branch} also did #{Enum.join(tasks, ", ")}, which main landed first: " <>
              "keep main's, drop the branch's copy"

    Enum.join(landed ++ doubled ++ red ++ lost ++ conflicted ++ full, "\n")
  end

  defp ship(ctx, branch, report, tries \\ 2) do
    case build(ctx, branch) do
      {:green, head, main} ->
        case push(ctx, head, main) do
          :ok ->
            # Read before `landed/4`, which archives the branch on origin: a
            # `origin/lane/NAME` names nothing afterwards.
            doubled =
              case doubled(ctx.root, main, branch) do
                [] -> []
                tasks -> [{branch, tasks}]
              end

            landed(ctx, branch, head, main)
            landed = report.landed ++ [{branch, head}]
            %{report | landed: landed, doubled: report.doubled ++ doubled}

          :moved when tries > 1 ->
            ship(ctx, branch, report, tries - 1)

          :moved ->
            red(
              report,
              branch,
              "origin/main moved twice while it shipped; run this command again"
            )

          {:error, message} ->
            red(report, branch, message)
        end

      {:conflict, paths} ->
        %{report | conflicted: report.conflicted ++ [{branch, paths}]}

      {:red, message} ->
        red(report, branch, message)

      {:lost, message} ->
        %{report | lost: report.lost ++ [{branch, message}]}

      {:error, message} ->
        red(report, branch, message)
    end
  end

  defp red(report, branch, message), do: %{report | red: report.red ++ [{branch, message}]}

  defp build(ctx, branch) do
    with :ok <- fetch(ctx),
         main = rev(ctx.root, "origin/main"),
         :ok <- tree(ctx, main),
         :ok <- merge(ctx, branch),
         :ok <- deps(ctx, main),
         :ok <- compile(ctx, branch),
         :ok <- guards(ctx, main, branch),
         :ok <- regenerate(ctx, main),
         :ok <- chain(ctx, main),
         :ok <- ash_sections(ctx),
         :ok <- static(ctx, branch),
         :ok <- tree_check(ctx, main) do
      {:green, rev(ctx.dir, "HEAD"), main}
    end
  end

  defp tree(ctx, main) do
    remove(ctx)
    File.mkdir_p!(Path.dirname(ctx.dir))

    case cmd(ctx.root, ["worktree", "add", "-q", "--detach", ctx.dir, main], ctx.env) do
      {_, 0} ->
        LaneNew.clone_in(ctx.root, ctx.dir)
        LaneNew.node_modules(ctx.root, ctx.dir, ctx.env)

      {out, _} ->
        {:red, "git worktree add failed in #{ctx.root}:\n" <> String.trim(out)}
    end
  end

  defp remove(ctx) do
    if File.exists?(ctx.dir) do
      cmd(ctx.root, ["worktree", "remove", "--force", ctx.dir], ctx.env)
      File.rm_rf!(ctx.dir)
    end

    cmd(ctx.root, ["worktree", "prune"], ctx.env)
  end

  defp merge(ctx, branch) do
    case cmd(ctx.dir, ["merge", "--no-edit", branch], ctx.env) do
      {_, 0} ->
        :ok

      {out, _} ->
        case Append.resolve(ctx.dir, ctx.env) do
          {:ok, _unions} ->
            :ok

          {:conflict, []} ->
            cmd(ctx.dir, ["merge", "--abort"], ctx.env)
            {:red, "merging #{branch} failed:\n" <> String.trim(out)}

          {:conflict, paths} ->
            cmd(ctx.dir, ["merge", "--abort"], ctx.env)
            {:conflict, paths}
        end
    end
  end

  defp regenerate(ctx, main), do: MergeDrivers.regenerate(ctx.dir, main, ctx.env)

  defp ash_sections(ctx), do: MergeDrivers.ash_sections(ctx.dir, ctx.env)

  # A child that ended with no verdict says nothing of the branch (`landing/FR-014`).
  defp failed(status, message),
    do: {if(StaticCheck.lost?(status), do: :lost, else: :red), message}

  defp deps(ctx, main) do
    case Land.deps(ctx.mix, ctx.dir, main, ctx.env) do
      :ok -> :ok
      {:error, message} -> {:red, message}
    end
  end

  defp compile(ctx, branch) do
    args = ["compile"]

    case Land.run_mix(ctx.mix, ctx.dir, args, ctx.env) do
      0 ->
        :ok

      status ->
        failed(
          status,
          "`mix #{Enum.join(args, " ")}` exited #{status} for #{branch}; its output is above"
        )
    end
  end

  # coding-loop/FR-10242
  defp chain(ctx, main) do
    {out, 0} = cmd(ctx.dir, ["diff", "--name-only", main, "HEAD"], ctx.env)

    out
    |> String.split("\n", trim: true)
    |> Enum.filter(&(&1 =~ @migration))
    |> Enum.map(&project/1)
    |> Enum.uniq()
    |> Enum.filter(&File.regular?(Path.join([ctx.dir, &1, "test/test_helper.exs"])))
    |> Enum.reduce_while(:ok, fn project, :ok ->
      case migrate(ctx, project) do
        :ok -> {:cont, :ok}
        red -> {:halt, red}
      end
    end)
  end

  defp project(path) do
    case path |> String.split("priv/repo/") |> hd() |> String.trim_trailing("/") do
      "" -> "."
      dir -> dir
    end
  end

  defp migrate(ctx, project) do
    deps = if project == ".", do: [], else: [{"MIX_DEPS_PATH", Path.join(ctx.dir, "deps")}]

    case Gatehouse.Migrations.build(ctx.dir, project, Land.child_env(deps ++ ctx.env), ctx.mix) do
      :ok -> :ok
      {:error, message} -> {:red, message}
    end
  end

  # gates/FR-1992
  defp static(ctx, branch) do
    with [] <- StaticCheck.unparsed(ctx.dir),
         0 <- Land.run_mix(ctx.mix, ctx.dir, ["gatehouse.static"], ctx.env) do
      :ok
    else
      [_ | _] = found ->
        {:red, "#{branch} leaves files that do not parse:\n" <> StaticCheck.format(found)}

      status ->
        failed(
          status,
          "`mix gatehouse.static` exited #{status} for #{branch}; its output is above"
        )
    end
  end

  # testing/FR-1403: the push hook's one check that reads the tree.
  defp tree_check(ctx, main) do
    args = ["gatehouse.openspec.tree_check", "HEAD", "--base", main]

    case Land.run_mix(ctx.mix, ctx.dir, args, ctx.env) do
      0 ->
        :ok

      status ->
        failed(status, "`mix #{Enum.join(args, " ")}` exited #{status}; its output is above")
    end
  end

  # landing/FR-012
  defp guards(ctx, main, branch) do
    case Gatehouse.Landing.guards(ctx.dir, main, ctx.mix, Land.child_env(ctx.env)) do
      :ok -> :ok
      {:error, found} -> {:red, "#{branch} changes protected paths:\n" <> found}
      {:lost, out} -> {:lost, "the guards gave no verdict on #{branch}:\n" <> out}
    end
  end

  # coding-loop/FR-256: the hook asks for a precommit pass, which no landing makes.
  defp push(ctx, head, main) do
    args = [
      "push",
      "--no-verify",
      "--force-with-lease=refs/heads/main:#{main}",
      "origin",
      "#{head}:refs/heads/main"
    ]

    case cmd(ctx.root, args, [Land.keepalive() | ctx.env]) do
      {_, 0} ->
        confirm(ctx, head)

      {out, _} ->
        with :ok <- fetch(ctx) do
          if rev(ctx.root, "origin/main") == main,
            do:
              {:error, "the push of #{head} failed and main did not move:\n" <> String.trim(out)},
            else: :moved
        end
    end
  end

  defp confirm(ctx, head) do
    case cmd(ctx.root, ["ls-remote", "origin", "refs/heads/main"], ctx.env) do
      {out, 0} ->
        case String.split(out) do
          [^head | _] -> :ok
          _ -> {:error, "pushed, but origin's main is not #{head}:\n" <> String.trim(out)}
        end

      {out, _} ->
        {:error, "pushed, but ls-remote failed in #{ctx.root}:\n" <> String.trim(out)}
    end
  end

  defp landed(ctx, branch, head, main) do
    with {:error, message} <- log(ctx.log, ctx.root, branch, head, main),
         do: Mix.shell().error(message)

    Land.prune(ctx.root, [branch])
  end

  # `coding-loop/FR-241`: the tasks open at the fork that both `main` and `branch` tick.
  defp doubled(root, main, branch) do
    {fork, 0} = cmd(root, ["merge-base", main, branch], [])
    fork = String.trim(fork)
    both = MapSet.intersection(tasks_files(root, fork, main), tasks_files(root, fork, branch))

    for path <- Enum.sort(both),
        ticked = ticked(root, main, path),
        %{id: id, box: box} when is_binary(id) <- Tasks.parse(show(root, fork, path)),
        box != :ticked and id in ticked and id in ticked(root, branch, path),
        do: "#{path |> Path.dirname() |> Path.basename()} #{id}"
  end

  defp tasks_files(root, from, to) do
    {out, 0} =
      cmd(root, ["diff", "--name-only", from, to, "--", "openspec/changes/**/tasks.md"], [])

    out |> String.split("\n", trim: true) |> MapSet.new()
  end

  defp ticked(root, ref, path),
    do: for(%{id: id, box: :ticked} <- Tasks.parse(show(root, ref, path)), do: id)

  defp show(root, ref, path) do
    case cmd(root, ["show", "#{ref}:#{path}"], []) do
      {body, 0} -> body
      _ -> nil
    end
  end

  defp full(_ctx, []), do: nil

  defp full(ctx, landed) do
    {_branch, head} = List.last(landed)
    flags = ["--branch", "main", "--sha", head, "--repo", ctx.root]

    case ctx.enqueue.(ctx.root, ["mix", "check"], ctx.env, flags) do
      {:ok, id} -> id
      {:error, message} -> "error: " <> message
    end
  end

  defp log(nil, _root, _branch, _head, _main), do: :ok

  defp log(path, root, branch, head, main) do
    row = [
      Date.to_iso8601(Date.utc_today()),
      "lagrange.ship",
      repo(root),
      "push main " <> head,
      "land " <> branch,
      "compiled; ls-remote origin main = " <> head,
      "git diff --binary #{head} #{main} | git apply --3way --index && " <>
        ~s(git commit -m "Undo push #{head}")
    ]

    case File.write(path, Enum.join(row, "\t") <> "\n", [:append]) do
      :ok -> :ok
      {:error, reason} -> {:error, "pushed #{head}, but #{path} was not written: #{reason}"}
    end
  end

  defp repo(root) do
    {common, 0} = cmd(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"], [])
    common |> String.trim() |> Path.dirname() |> Path.basename()
  end

  defp known(root, branches) do
    case Enum.reject(branches, &rev(root, &1)) do
      [] -> :ok
      missing -> {:error, "no such branch: #{Enum.join(missing, ", ")}; nothing shipped"}
    end
  end

  # A fresh clone names no hooks (`landing/FR-010`) and an older one runs older drivers.
  defp fetch(ctx) do
    with {_, 0} <- cmd(ctx.root, ["fetch", "--prune", "origin"], ctx.env),
         :ok <- Githooks.merge_drivers(ctx.root) do
      Githooks.install(ctx.root)
      :ok
    else
      {:error, names} -> {:error, "no merge driver #{Enum.join(names, ", ")} in #{ctx.root}"}
      {out, _} -> {:error, "fetch origin failed in #{ctx.root}:\n" <> String.trim(out)}
    end
  end

  defp rev(dir, ref) do
    case cmd(dir, ["rev-parse", "--verify", "-q", ref <> "^{commit}"], []) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp indent(text), do: text |> String.split("\n") |> Enum.map_join("\n", &("  " <> &1))

  defp cmd(dir, args, env),
    do: System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true)
end
