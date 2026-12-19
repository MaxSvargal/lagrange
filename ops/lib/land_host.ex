defmodule Ops.Land.Host do
  @moduledoc """
  One command from a host prepush to the declared refs (`coding-loop/FR-649`):
  `mix lagrange.land --prepush SHORT` or `--train BRANCH`.

  It waits on the run with the host's own `lagrange-prepush --wait SHORT` or
  `--attach BRANCH` over ssh and refuses on any non-zero exit (design D1).
  The proved commit is R of `refreshed S to R`, else the run's commit, read
  after a fetch of the handback remote. When the remote's `main` already
  contains R the landing is done there, and only the declared refs that lag
  get that `main` (D4); when `main` moved past R, it refuses. Otherwise the
  pass is imported, with the records patch beside the run's log, in a
  detached throwaway worktree at R, and that worktree's row is recorded in
  the caller's `_build/prepush.passed` (D2). The caller's branch, index and
  work tree never change.

  With `:push` each remote of `land: [publish:]` gets one atomic push of the
  landed commit to its declared refs, each leased on the value `git
  ls-remote` read just before, through the repository's hooks (D3); no
  other remote or ref is pushed. Without it the pushes are printed.
  """

  alias Gatehouse.Handback.Host, as: Handback
  alias Gatehouse.OpenSpec.LaneNew
  alias Gatehouse.OpenSpec.Metrics.Landed
  alias Gatehouse.PassImport

  # ssh's own exit status when it cannot connect or the connection drops.
  @unreachable 255

  @type run :: {:prepush, String.t()} | {:train, String.t()}
  @type outcome :: %{
          commit: String.t(),
          pushes: [[String.t()]],
          pushed: boolean(),
          lines: [String.t()]
        }

  @doc """
  Lands `run` from checkout `root`. Options: `:host` (the `handback:` host,
  `%{host:, path:, remote:}`), `:publish` (`[{remote, [ref]}]`), `:push`,
  `:dir` (the throwaway tree, default `<repo>-wt/land-SHORT`), `:env`
  (extra environment for git) and `:host_cmd` (replaces `System.cmd/3` for
  every ssh command, a `(command, args -> {output, status})`).
  """
  @spec run(Path.t(), run(), keyword()) :: {:ok, outcome()} | {:error, String.t()}
  def run(root, run, opts) do
    host = Keyword.fetch!(opts, :host)
    publish = Keyword.get(opts, :publish, [])

    ctx = %{
      root: root,
      host: host,
      publish: publish,
      push?: opts[:push] == true,
      env: Keyword.get(opts, :env, []),
      cmd: Keyword.get(opts, :host_cmd, &cmd/2),
      dir: opts[:dir]
    }

    with :ok <- check_publish(publish),
         {:ok, waited} <- wait(ctx, run),
         {:ok, short} <- proved(run, waited),
         :ok <- git(ctx, ["fetch", "-q", host.remote], "fetch #{host.remote}"),
         {:ok, commit} <- resolve(ctx, short),
         main = rev(ctx.root, "refs/remotes/#{host.remote}/main") do
      cond do
        main != nil and ancestor?(ctx, commit, main) ->
          rerun(ctx, commit, main)

        main != nil and not ancestor?(ctx, main, commit) ->
          {:error,
           "#{host.remote}/main #{main} moved past #{commit}, which does not contain it: " <>
             "nothing was imported or pushed; land a train built on the new main"}

        true ->
          land(ctx, commit, Handback.records_path(waited))
      end
    end
  end

  @doc "The text a landing prints."
  @spec format(outcome()) :: String.t()
  def format(outcome) do
    verb = if outcome.pushed, do: "pushed", else: "push with"

    Enum.join(
      outcome.lines ++
        if(outcome.pushes == [],
          do: [],
          else: ["#{verb}:" | Enum.map(outcome.pushes, &("  git " <> Enum.join(&1, " ")))]
        ),
      "\n"
    )
  end

  defp check_publish(publish) do
    if is_list(publish) and publish != [] and
         Enum.all?(publish, &match?({remote, [_ | _]} when is_binary(remote), &1)),
       do: :ok,
       else:
         {:error,
          "land: [publish:] in .gatehouse.exs must list {remote, [ref, ...]}, got #{inspect(publish)}"}
  end

  defp wait(ctx, run) do
    line =
      case run do
        {:prepush, short} -> "lagrange-prepush --wait #{word(short)}"
        {:train, branch} -> "lagrange-prepush --attach #{word(branch)}"
      end

    case ctx.cmd.("ssh", ["-o", "BatchMode=yes", ctx.host.host, line]) do
      {out, 0} ->
        {:ok, out}

      {out, @unreachable} ->
        {:error,
         "lost #{ctx.host.host} while waiting on the run: #{first_line(out)}; nothing was imported, " <>
           "run the command again"}

      {out, status} ->
        {:error,
         "the run on #{ctx.host.host} exited #{status}: #{first_line(out)}; nothing was pushed"}
    end
  end

  # D1: R of `refreshed S to R`, else the run's own commit.
  defp proved(run, waited) do
    refreshed = Regex.run(~r/^refreshed \S+ to (\S+)$/m, waited)
    passed = Regex.run(~r/^prepush (\S+) passed/m, waited)

    cond do
      refreshed -> {:ok, Enum.at(refreshed, 1)}
      passed -> {:ok, Enum.at(passed, 1)}
      match?({:prepush, _}, run) -> {:ok, elem(run, 1)}
      true -> {:error, "the run's wait named no passed commit: #{first_line(waited)}"}
    end
  end

  defp resolve(ctx, short) do
    case rev(ctx.root, short) do
      nil -> {:error, "#{short} names no single commit after a fetch of #{ctx.host.remote}"}
      sha -> {:ok, sha}
    end
  end

  # D4: the landing is done on the handback remote; only the declared refs
  # that do not contain the proved commit get its main.
  defp rerun(ctx, commit, main) do
    with {:ok, refs} <- read_refs(ctx) do
      lagging =
        for {remote, values} <- refs,
            pairs = Enum.reject(values, fn {_ref, old} -> old && ancestor?(ctx, commit, old) end),
            pairs != [],
            do: {remote, pairs}

      if lagging == [] do
        {:ok,
         %{commit: main, pushes: [], pushed: false, lines: ["#{short(commit)} already landed"]}}
      else
        publish(ctx, main, lagging, ["#{short(commit)} is on #{ctx.host.remote}/main"])
      end
    end
  end

  defp land(ctx, commit, records) do
    dir = Path.expand(ctx.dir || LaneNew.default_dir(ctx.root, "land-" <> short(commit)))

    imported =
      try do
        with :ok <- tree(ctx, dir, commit),
             {:ok, patch} <- fetch_records(ctx, records),
             {:ok, line} <- import_host(ctx, dir, commit, patch),
             landed = rev(dir, "HEAD"),
             {:ok, _} <- import_local(ctx, dir, landed) do
          {:ok, landed, line}
        end
      after
        remove(ctx, dir)
      end

    with {:ok, landed, line} <- imported,
         {:ok, refs} <- read_refs(ctx) do
      publish(ctx, landed, refs, [line])
    end
  end

  defp fetch_records(ctx, records) do
    case Handback.fetch_records(ctx.cmd, ctx.host.host, records) do
      {:ok, patch} -> {:ok, patch}
      {:pending, reason} -> {:error, reason <> "; nothing was imported"}
    end
  end

  defp import_host(ctx, dir, commit, patch) do
    remote = %{target: ctx.host.host, path: ctx.host.path}

    try do
      case PassImport.import_pass("prepush", commit, remote, dir,
             runner: Handback.reader(ctx.cmd),
             patch: patch
           ) do
        {:ok, line} -> {:ok, line}
        {:error, message} -> {:error, "the host's pass did not import: " <> message}
      end
    after
      if patch, do: File.rm(patch)
    end
  end

  # D2: the throwaway tree's row goes into the caller's ledger.
  defp import_local(ctx, dir, landed) do
    remote = %{target: "land-" <> short(landed), path: dir}

    case PassImport.import_pass("prepush", landed, remote, ctx.root, runner: &read_local/2) do
      {:ok, line} ->
        {:ok, line}

      {:error, message} ->
        {:error, "the pass of #{landed} did not reach this checkout: " <> message}
    end
  end

  defp read_local(_target, path) do
    case File.read(path) do
      {:ok, text} -> {:ok, text}
      {:error, reason} -> {:error, inspect(reason)}
    end
  end

  # The declared refs with the values `git ls-remote` reads now, nil for none.
  defp read_refs(ctx) do
    Enum.reduce_while(ctx.publish, {:ok, []}, fn {remote, refs}, {:ok, acc} ->
      case cmd_git(ctx, ["ls-remote", remote | Enum.map(refs, &("refs/heads/" <> &1))]) do
        {out, 0} ->
          seen =
            for line <- String.split(out, "\n", trim: true),
                [sha, "refs/heads/" <> ref] <- [String.split(line, "\t")],
                into: %{},
                do: {ref, sha}

          {:cont, {:ok, acc ++ [{remote, Enum.map(refs, &{&1, seen[&1]})}]}}

        {out, _} ->
          {:halt, {:error, "could not read #{remote}: #{first_line(out)}; nothing was pushed"}}
      end
    end)
  end

  defp publish(ctx, commit, refs, lines) do
    pushes = for {remote, pairs} <- refs, do: push_args(remote, commit, pairs)
    outcome = %{commit: commit, pushes: pushes, pushed: false, lines: lines}

    if ctx.push? do
      before = rev(ctx.root, "refs/remotes/#{ctx.host.remote}/main")

      Enum.reduce_while(pushes, :ok, fn args, :ok ->
        case cmd_git(ctx, args) do
          {_, 0} ->
            {:cont, :ok}

          {out, _} ->
            {:halt, {:error, "git #{Enum.join(args, " ")} failed:\n" <> String.trim(out)}}
        end
      end)
      |> case do
        :ok ->
          with {:error, line} <- Landed.record(ctx.root, before, commit),
               do: Mix.shell().error(line)

          {:ok, %{outcome | pushed: true}}

        error ->
          error
      end
    else
      {:ok, outcome}
    end
  end

  defp push_args(remote, commit, pairs) do
    leases = for {ref, old} <- pairs, do: "--force-with-lease=refs/heads/#{ref}:#{old}"
    targets = for {ref, _old} <- pairs, do: "#{commit}:refs/heads/#{ref}"
    ["push", "--atomic" | leases] ++ [remote | targets]
  end

  defp tree(ctx, dir, commit) do
    remove(ctx, dir)
    File.mkdir_p!(Path.dirname(dir))
    git(ctx, ["worktree", "add", "-q", "--detach", dir, commit], "git worktree add")
  end

  defp remove(ctx, dir) do
    if File.exists?(dir) do
      cmd_git(ctx, ["worktree", "remove", "--force", dir])
      File.rm_rf!(dir)
    end

    cmd_git(ctx, ["worktree", "prune"])
  end

  defp ancestor?(ctx, a, b),
    do: match?({_, 0}, cmd_git(ctx, ["merge-base", "--is-ancestor", a, b]))

  defp rev(dir, ref) do
    case System.cmd("git", ["-C", dir, "rev-parse", "--verify", "-q", ref <> "^{commit}"],
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp git(ctx, args, step) do
    case cmd_git(ctx, args) do
      {_, 0} -> :ok
      {out, _} -> {:error, "#{step} failed in #{ctx.root}:\n" <> String.trim(out)}
    end
  end

  defp cmd_git(ctx, args),
    do: System.cmd("git", ["-C", ctx.root | args], env: ctx.env, stderr_to_stdout: true)

  defp short(sha), do: String.slice(sha, 0, 8)

  defp word(text) do
    if text =~ ~r/\A[A-Za-z0-9._\/@:=+-]+\z/,
      do: text,
      else: "'" <> String.replace(text, "'", "'\\''") <> "'"
  end

  defp first_line(out),
    do: out |> String.split("\n", trim: true) |> List.first("no output") |> String.trim()

  defp cmd(command, args) do
    System.cmd(command, args, stderr_to_stdout: true)
  rescue
    error in ErlangError -> {Exception.message(error), @unreachable}
  end
end
