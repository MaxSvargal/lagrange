defmodule Ops.Land do
  @moduledoc """
  The orchestrator's landing of branches up to the push
  (`coding-loop/FR-249`): a `land/NAME` worktree from `origin/main` made
  by `Gatehouse.OpenSpec.LaneNew`, each branch merged as the orchestrator,
  `origin/main` merged in, one `mix prepush` (`--since origin/green` when
  `green` was the merged `main`), then `origin/main` fetched again: when it
  moved, it is merged and the prepush reruns once (`coding-loop/FR-251`).
  After a merge that changed a `mix.lock`, `mix deps.get` runs in that
  lock's directory before the prepush (`coding-loop/FR-255`). Before it, one `mix lagrange.loop rehearse` runs over
  every open change whose `rehearsal.txt` is stale or missing (`coding-loop/FR-266`) and
  one commit holds their files (`coding-loop/FR-246`, `coding-loop/FR-351`). It returns
  the atomic leased push of `HEAD` to `main` and `green` and never pushes. The first failing step stops it with that step's fix; an
  existing `land/NAME` tree is reused, so running it again continues.
  """

  alias Gatehouse.OpenSpec.LaneNew
  alias Ops.LoopRehearsal

  @unset ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS)
  @rounds 2
  @ssh "ssh -o ServerAliveInterval=20 -o ServerAliveCountMax=200"

  @doc """
  Prunes the finished worktrees of `branches` after they landed on a pushed
  `main` (`testing/FR-1340`), printing each line. A failure prints one line
  and changes nothing about the landing. Returns the lines.
  """
  @spec prune(Path.t(), [String.t()]) :: [String.t()]
  def prune(root, branches) do
    {:ok, lines} = Agent.start_link(fn -> [] end)

    report = fn line ->
      Agent.update(lines, &[line | &1])
      Mix.shell().info(line)
    end

    try do
      %{freed: freed} = Gatehouse.Worktrees.Prune.run(root, only: branches, report: report)
      report.("freed " <> Gatehouse.Disk.size(freed))
    rescue
      error -> report.("prune failed: " <> Exception.message(error))
    end

    result = lines |> Agent.get(& &1) |> Enum.reverse()
    Agent.stop(lines)
    result
  end

  @doc """
  Lands `branches` from checkout `root`. Options: `:name` (default the
  first branch's last segment), `:dir` (default `<repo>-wt/land-NAME`),
  `:mix` (the executable, default `mix`) and `:env` (extra environment
  for every step).
  """
  @spec run(Path.t(), [String.t()], keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def run(root, [first | _] = branches, opts \\ []) do
    name = opts[:name] || Path.basename(first)
    dir = dir(root, branches, opts)
    env = env(opts)
    mix = opts[:mix] || "mix"

    with :ok <- git(root, ["fetch", "--prune", "origin"], env, "fetch origin"),
         :ok <- known(root, branches),
         :ok <- tree(root, name, dir, env),
         before = head(dir, env),
         :ok <- merge(dir, branches, env),
         :ok <- deps(mix, dir, before, env),
         :ok <- gated(mix, dir, env, @rounds) do
      {:ok, ~s(GIT_SSH_COMMAND="#{@ssh}" git -C #{dir} ) <> Enum.join(push(dir, env), " ")}
    end
  end

  @doc """
  The git arguments of the atomic push of `dir`'s head to `main` and
  `green`, each leased on the fetched `origin` ref; no `green` lease when
  `origin/green` is absent.
  """
  @spec push(Path.t(), [{String.t(), String.t()}]) :: [String.t()]
  def push(dir, env) do
    leases =
      for ref <- ["main", "green"],
          sha = rev(dir, "origin/" <> ref, env),
          sha != nil,
          do: "--force-with-lease=refs/heads/#{ref}:#{sha}"

    ["push", "--atomic" | leases] ++ ["origin", "HEAD:main", "HEAD:green"]
  end

  @doc "The land tree `run/3` uses for these branches and options."
  @spec dir(Path.t(), [String.t()], keyword()) :: Path.t()
  def dir(root, [first | _], opts) do
    name = opts[:name] || Path.basename(first)
    Path.expand(opts[:dir] || LaneNew.default_dir(root, "land-" <> name))
  end

  @doc "The environment of every step: the orchestrator actor and `:env`."
  @spec env(keyword()) :: [{String.t(), String.t()}]
  def env(opts), do: [{"GATEHOUSE_ACTOR", "orchestrator"} | opts[:env] || []]

  @doc "The ssh keepalives a push from a land tree carries."
  @spec keepalive() :: {String.t(), String.t()}
  def keepalive, do: {"GIT_SSH_COMMAND", @ssh}

  defp gated(mix, dir, env, rounds) do
    with :ok <- git(dir, ["fetch", "--prune", "origin"], env, "fetch origin"),
         before = head(dir, env),
         since = since(dir, env),
         :ok <- main(dir, env),
         :ok <- deps(mix, dir, before, env),
         :ok <- rehearse(mix, dir, env),
         :ok <- gate(mix, dir, ["prepush" | since], env),
         :ok <- git(dir, ["fetch", "--prune", "origin"], env, "fetch origin") do
      case ancestor(dir, env) do
        :moved when rounds > 1 -> gated(mix, dir, env, rounds - 1)
        :moved -> {:error, moved(dir)}
        other -> other
      end
    end
  end

  # One rehearsal turn serves every pending change and one commit holds
  # their records (`coding-loop/FR-351`).
  defp rehearse(mix, dir, env) do
    case LoopRehearsal.pending(dir) do
      [] -> :ok
      names -> rehearse(mix, dir, env, names)
    end
  end

  defp rehearse(mix, dir, env, names) do
    files = Enum.map(names, &LoopRehearsal.record(dir, &1))
    subject = "Rehearse #{length(names)} open change" <> if(length(names) == 1, do: "", else: "s")
    body = "On the landed tree, one turn for:\n\n" <> Enum.map_join(names, "\n", &"- #{&1}")

    with 0 <- run_mix(mix, dir, ["lagrange.loop", "rehearse" | names], env),
         :ok <- git(dir, ["add" | files], env, "git add"),
         :ok <- commit_rehearsal(dir, files, subject, body, env) do
      :ok
    else
      status when is_integer(status) ->
        {:error,
         "`mix lagrange.loop rehearse #{Enum.join(names, " ")}` failed in #{dir}; its output is above.\nfix: run it there, commit, then run this command again"}

      error ->
        error
    end
  end

  # A rehearsal that found nothing to rehearse leaves its record as it was: nothing is
  # staged, so there is nothing to commit, and the landing goes on.
  defp commit_rehearsal(dir, files, subject, body, env) do
    case cmd(dir, ["diff", "--cached", "--quiet", "--" | files], env) do
      {_, 0} -> :ok
      _ -> git(dir, ["commit", "-q", "-m", subject, "-m", body], env, "commit rehearsal")
    end
  end

  defp since(dir, env) do
    case rev(dir, "origin/green", env) do
      nil -> []
      green -> if green == rev(dir, "origin/main", env), do: ["--since", "origin/green"], else: []
    end
  end

  defp rev(dir, ref, env) do
    case cmd(dir, ["rev-parse", "--verify", "-q", ref <> "^{commit}"], env) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp main(dir, env) do
    case cmd(dir, ["merge", "--no-edit", "origin/main"], env) do
      {_, 0} ->
        :ok

      {out, _} ->
        {paths, _} = cmd(dir, ["diff", "--name-only", "--diff-filter=U"], env)
        cmd(dir, ["merge", "--abort"], env)

        {:error,
         "merging origin/main failed in #{dir}; aborted. Conflicts:\n" <>
           "#{String.trim(paths)}\n#{String.trim(out)}\n" <>
           "fix: `git -C #{dir} merge --no-edit origin/main`, resolve, " <>
           "`git -C #{dir} commit --no-edit`, then run this command again"}
    end
  end

  defp known(root, branches) do
    verify = &cmd(root, ["rev-parse", "--verify", "-q", &1 <> "^{commit}"], [])

    case Enum.reject(branches, &match?({_, 0}, verify.(&1))) do
      [] -> :ok
      missing -> {:error, "no such branch: #{Enum.join(missing, ", ")}; nothing created"}
    end
  end

  defp tree(root, name, dir, env) do
    branch = "land/" <> name

    cond do
      not File.dir?(dir) ->
        opts = [base: "origin/main", dir: dir, branch: branch, env: env]
        with {:ok, _dir} <- LaneNew.create(root, "land-" <> name, opts), do: :ok

      current(dir, env) == branch ->
        :ok

      true ->
        {:error,
         "#{dir} exists and is not on #{branch}.\n" <>
           "fix: pass --name, or `git -C #{root} worktree remove #{dir}`"}
    end
  end

  defp current(dir, env) do
    {out, _} = cmd(dir, ["branch", "--show-current"], env)
    String.trim(out)
  end

  defp merge(dir, branches, env) do
    Enum.reduce_while(branches, :ok, fn branch, :ok ->
      case cmd(dir, ["merge", "--no-edit", branch], env) do
        {_, 0} ->
          {:cont, :ok}

        {out, _} ->
          {:halt,
           {:error,
            "merging #{branch} failed in #{dir}:\n#{String.trim(out)}\n" <>
              "fix: resolve it there, `git -C #{dir} commit --no-edit`, " <>
              "then run this command again"}}
      end
    end)
  end

  defp gate(mix, dir, [step | _] = args, env) do
    case run_mix(mix, dir, args, env) do
      0 ->
        :ok

      _ ->
        {:error,
         "`mix #{step}` failed in #{dir}; its report above names each step's fix.\n" <>
           "fix: apply it there (`mix fix` takes the mechanical ones), commit, " <>
           "then run this command again"}
    end
  end

  @doc false
  def deps(mix, dir, before, env) do
    {out, _} = cmd(dir, ["diff", "--name-only", before, "HEAD"], env)

    out
    |> String.split("\n", trim: true)
    |> Enum.filter(&(Path.basename(&1) == "mix.lock"))
    |> Enum.map(&Path.join(dir, Path.dirname(&1)))
    |> Enum.reduce_while(:ok, fn cwd, :ok ->
      case run_mix(mix, cwd, ["deps.get"], env) do
        0 ->
          {:cont, :ok}

        _ ->
          {:halt,
           {:error,
            "`mix deps.get` failed in #{cwd}; its output is above.\n" <>
              "fix: run it there, then run this command again"}}
      end
    end)
  end

  @doc false
  def run_mix(mix, cwd, args, env) do
    {_, status} =
      System.cmd(mix, args,
        cd: cwd,
        env: child_env(env),
        into: IO.stream(:stdio, :line),
        stderr_to_stdout: true
      )

    status
  end

  @doc false
  def child_env(env), do: Enum.map(@unset, &{&1, nil}) ++ env

  defp head(dir, env) do
    {out, _} = cmd(dir, ["rev-parse", "HEAD"], env)
    String.trim(out)
  end

  @doc "`:ok` when the fetched `origin/main` is an ancestor of `dir`'s head, `:moved` when not."
  @spec ancestor(Path.t(), [{String.t(), String.t()}]) :: :ok | :moved | {:error, String.t()}
  def ancestor(dir, env) do
    case cmd(dir, ["merge-base", "--is-ancestor", "origin/main", "HEAD"], env) do
      {_, 0} ->
        :ok

      {_, 1} ->
        :moved

      {out, _} ->
        {:error, "could not compare origin/main with #{dir}:\n" <> String.trim(out)}
    end
  end

  defp moved(dir) do
    "origin/main moved past this tree's base.\n" <>
      "fix: `git -C #{dir} merge --no-edit origin/main`, then run this command again"
  end

  defp git(dir, args, env, step) do
    case cmd(dir, args, env) do
      {_, 0} -> :ok
      {out, _} -> {:error, "#{step} failed in #{dir}:\n" <> String.trim(out)}
    end
  end

  defp cmd(dir, args, env),
    do: System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true)
end
