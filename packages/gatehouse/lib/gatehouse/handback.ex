defmodule Gatehouse.Handback do
  @moduledoc """
  The end of a lane (`testing/FR-1034`). It refuses a checkout with
  uncommitted or untracked work, naming the paths. Otherwise it merges the
  base into a throwaway worktree of the lane's head, renumbers the lane's
  draft ids the base took (`verification/FR-1031`, through the `handback/3`
  of each extension `.gatehouse.exs` names), runs the whole-tree
  checks there with a clone of the lane's `deps/` and a clone of its `_build/`, records
  the verdict under the merged tree's hash in `Gatehouse.Verdicts` and
  removes the throwaway worktree. The lane's own worktree is left as it was,
  but for the renumbering commit and the hand-back's slot under its ignored
  `_build/`: the throwaway worktree sits at one path per lane there, and each
  ignored `_build/` of it waits in the slot for the next run, which compiles
  only what changed (`prepare-a-worktree-once-per-lock` 4.1).

  The checks are the prepush gate (`docs/agents/gates.md` T4 re-runs
  T2), `mix gatehouse.run prepush --json`, then the seed repeat
  (`testing/FR-009`) of each package whose test files the lane changed.
  With a loop host (`run/2`) the workstation runs only the fast checks.

  With `cheap:` a lane runs it itself (`gates/FR-082`): the base is the remote's, fetched, the
  checks are `mix gatehouse.static` alone, every red is printed with its fix, and the verdict's
  gate is `handback-cheap`.

  With `--quick` a lane ends its work (`gates/FR-2003`, `Gatehouse.Handback.Quick`): no merge, no
  verdict, the static steps over the files it changed.
  """
  @moduledoc tier: :public

  alias Gatehouse.{Base, Config, Gates, LaneReport, PackageSurface, Verdicts}
  alias Gatehouse.Handback.{Checks, Host, Quick, Report, Slot}
  alias Gatehouse.HeavyRun.Remote
  alias Gatehouse.Tests.{Lanes, Repeat}

  @tail 40
  @seeds 3
  @cheap ["mix", "gatehouse.static", "--format", "json"]
  @fast ["mix", "gatehouse.run", "precommit", "--all", "--json"]

  @doc """
  Hands back the lane at `root`. `base:` the ref to merge (`Gatehouse.Base`
  by default), `command:` the checks' argv, `renumber:` a
  `(merged, root, base -> :ok | {:renumbered, text} | {:error, text})`,
  `repeat:` a `(merged, dirs, base -> :ok | {:ok, base_flakes} | {:error, text})` run over the
  packages whose test files the lane changed, `cmd:` an
  `(argv, dir, env -> {output, status})` that runs the checks.

  With a loop host in `.gatehouse.exs` (`handback: [host:, path:, remote:,
  fast:]`, `testing/FR-1210`) the checks are `fast:`, by default `mix
  gatehouse.run precommit --all --json`, which takes no heavy-run slot of
  `testing/FR-935` and holds no canary, and it prints the prepush steps it
  left to the host. Every exit writes the lane's report (`Report`).
  """
  @spec run(Path.t(), keyword()) :: {:ok, Verdicts.verdict()} | {:error, String.t()}
  def run(root, opts \\ []) do
    Report.around(root, fn ->
      if Application.get_env(:gatehouse, :reap_worktrees, true),
        do: Gatehouse.Handback.Reap.run(root)

      with {:ok, base} <- base(root, opts), do: hand_back(root, base, opts)
    end)
  end

  defp base(root, opts) do
    cond do
      opts[:base] -> {:ok, opts[:base]}
      opts[:cheap] -> remote_base(root)
      true -> {:ok, Base.ref(root)}
    end
  end

  @doc """
  The base branch as the remote of `handback: [remote:]` (default `server`) holds it, fetched
  first: `{:ok, "REMOTE/BRANCH"}`, or `{:error, reason}` when the fetch fails (`gates/FR-083`).
  """
  @spec remote_base(Path.t()) :: {:ok, String.t()} | {:error, String.t()}
  def remote_base(root) do
    remote = Keyword.get(Config.section(:handback, root), :remote, "server")
    branch = :base |> Config.get("main", root) |> String.replace(~r{^(origin|#{remote})/}, "")
    ref = "#{remote}/#{branch}"

    case git(root, ["fetch", "-q", remote, "+refs/heads/#{branch}:refs/remotes/#{ref}"]) do
      {:ok, _} ->
        {:ok, ref}

      :error ->
        {:error,
         "hand-back: #{remote} did not give its #{branch}, so there is no current base to merge\n" <>
           "fix: git fetch #{remote} #{branch}"}
    end
  end

  defp hand_back(root, base, opts) do
    with :ok <- clean(root),
         :ok <- installed(root),
         {:ok, host} <- if(opts[:cheap], do: {:ok, nil}, else: loop_host(root)),
         {:ok, head} <- git(root, ["rev-parse", "HEAD"]),
         {:ok, tip} <- git(root, ["rev-parse", "--verify", "-q", base <> "^{commit}"]) do
      opts = Keyword.merge(opts, loop_host: host, tip: tip)
      trial(root, head, base, opts, _renumbered = false)
    else
      {:error, message} -> {:error, message}
      :error -> {:error, "hand-back: no base #{base} to merge"}
    end
  end

  defp clean(root) do
    case git(root, ["status", "--porcelain", "--untracked-files=all"]) do
      {:ok, ""} ->
        :ok

      {:ok, status} ->
        paths = Enum.map_join(String.split(status, "\n"), "\n", &("  " <> &1))

        {:error,
         "hand-back refused: commit or remove the uncommitted work first, nothing was merged:\n" <>
           paths}

      :error ->
        {:error, "hand-back: #{root} is not a git checkout"}
    end
  end

  # The directories beside each `package.json` the lane tracks, `.` for its
  # root (`testing/FR-1295`).
  defp package_dirs(root) do
    case git(root, ["ls-files", "--", ":(glob)**/package.json"]) do
      {:ok, files} ->
        for file <- String.split(files, "\n", trim: true),
            dir = Path.dirname(file),
            "node_modules" not in Path.split(dir),
            do: dir

      :error ->
        []
    end
  end

  # ⚠️ A lane's setup installs `assets/node_modules` (`mix gatehouse.lane.new`); without it
  # the trial's checks fail later on a missing directory.
  @installed ["assets"]

  defp installed(root) do
    case for(
           dir <- package_dirs(root),
           dir in @installed,
           not File.dir?(Path.join([root, dir, "node_modules"])),
           do: dir
         ) do
      [] ->
        :ok

      missing ->
        {:error,
         "hand-back refused: #{Enum.join(missing, ", ")} in #{root} tracks package.json but has no node_modules; the lane's setup (`mix gatehouse.lane.new`) installs it; nothing was merged"}
    end
  end

  defp trial(root, head, base, opts, renumbered?) do
    {dir, slot} = Slot.take(root)

    try do
      with :ok <- Slot.clear(root, dir),
           {:ok, _} <- git(root, ["worktree", "add", "-q", "--detach", dir, head]),
           :ok <- Slot.restore(slot, dir),
           :ok <- merge(dir, base),
           {:ok, tree} <- git(dir, ["write-tree"]) do
        case renumber(opts, dir, root, base) do
          :ok ->
            check(root, dir, %{"tree" => tree, "commit" => head}, opts)

          {:renumbered, _text} when renumbered? ->
            {:error, "hand-back: renumbering did not settle"}

          {:renumbered, text} ->
            {:renumbered, text}

          {:error, message} ->
            {:error, message}
        end
      else
        {:error, message} -> {:error, message}
        :error -> {:error, "hand-back: git could not set up the trial merge in #{dir}"}
      end
    after
      Slot.park(slot, dir)
      git(root, ["worktree", "remove", "--force", dir])
      File.rm_rf(dir)
      git(root, ["worktree", "prune"])
      Slot.release(slot)
    end
    |> case do
      {:renumbered, text} ->
        Mix.shell().info(text)
        {:ok, head} = git(root, ["rev-parse", "HEAD"])
        trial(root, head, base, opts, true)

      other ->
        other
    end
  end

  defp merge(dir, base) do
    case System.cmd("git", ["merge", "--no-commit", "--no-ff", "-q", base],
           cd: dir,
           stderr_to_stdout: true
         ) do
      {_, 0} ->
        :ok

      {out, _} ->
        conflicts =
          case git(dir, ["diff", "--name-only", "--diff-filter=U"]) do
            {:ok, ""} ->
              String.trim(out)

            {:ok, files} ->
              "conflicts in:\n" <> Enum.map_join(String.split(files), "\n", &("  " <> &1))

            :error ->
              String.trim(out)
          end

        {:error,
         "hand-back: merging #{base} into the lane fails; merge it in the lane:\n" <> conflicts}
    end
  end

  defp renumber(opts, dir, root, base) do
    hooks =
      case Keyword.fetch(opts, :renumber) do
        {:ok, fun} -> [fun]
        :error -> extension_hooks(root)
      end

    Enum.reduce_while(hooks, :ok, fn hook, :ok ->
      case hook.(dir, root, base) do
        :ok -> {:cont, :ok}
        other -> {:halt, other}
      end
    end)
  end

  defp extension_hooks(root) do
    for extension <- Config.get(:extensions, [], root),
        function_exported?(extension, :handback, 3),
        do: &extension.handback/3
  end

  defp check(root, dir, verdict, opts) do
    deps = Path.join(root, "deps")
    build = Path.join(root, "_build")
    trial_build = Path.join(dir, "_build")
    if File.dir?(build) and not File.dir?(trial_build), do: clone_entries(build, trial_build)
    if File.dir?(build), do: relink(build, trial_build)
    trial_deps = Path.join(dir, "deps")
    if File.dir?(deps), do: clone_dir(deps, trial_deps)

    for package <- package_dirs(root),
        from = Path.join([root, package, "node_modules"]),
        File.dir?(from),
        do: clone_dir(from, Path.join([dir, package, "node_modules"]))

    # `GATEHOUSE_HANDBACK=1` lets the `time_budget` step refuse (`testing/FR-1103`).
    env =
      [{"GATEHOUSE_HANDBACK", "1"}] ++
        for name <- ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS),
            do: {name, nil}

    if opts[:cheap],
      do: cheap(root, dir, verdict, env, opts),
      else: whole(root, dir, verdict, env, opts)
  end

  defp cheap(root, dir, verdict, env, opts) do
    {out, status} = Keyword.get(opts, :cmd, &Checks.run/3).(@cheap, dir, env)
    failed = if status == 0, do: [], else: failed(out, Enum.join(@cheap, " "))
    status = if failed == [], do: "ok", else: "failed"
    gate = %{"gate" => "handback-cheap", "base" => opts[:tip], "status" => status}
    verdict = verdict |> Map.merge(gate) |> Map.put("failed", failed)
    Verdicts.record(root, verdict)

    if failed == [],
      do: {:ok, verdict},
      else:
        {:error,
         "hand-back: #{length(failed)} cheap checks are red on the merge with #{opts[:tip]}:\n" <>
           Enum.map_join(failed, "\n", &cheap_line/1)}
  end

  defp cheap_line(%{"fix" => fix} = red) when is_binary(fix),
    do: "  #{red["step"]}: #{red["finding"]}; fix: #{fix}"

  defp cheap_line(red), do: "  #{red["step"]}: #{red["finding"]}"

  defp whole(root, dir, verdict, env, opts) do
    host = opts[:loop_host]
    say_split(root, host)
    argv = Keyword.get_lazy(opts, :command, fn -> command(host) end)
    {out, status} = Keyword.get(opts, :cmd, &Checks.run/3).(argv, dir, env)

    {out, failed} =
      if status == 0,
        do: repeat(root, dir, verdict["commit"], opts),
        else: {out, failed(out, Enum.join(argv, " "))}

    {status, failed, out, pending} = heavy(root, verdict["commit"], host, {out, failed}, opts)
    verdict = Map.merge(verdict, %{"gate" => "handback", "status" => status, "failed" => failed})
    verdict = if pending == [], do: verdict, else: Map.put(verdict, "pending", pending)
    Verdicts.record(root, verdict)
    result(status, verdict, out)
  end

  # The heavy tiers on the loop host once the fast checks passed
  # (`testing/FR-1211`): `{status, failed, output, pending commands}`.
  defp heavy(root, sha, host, {out, []}, opts) when host != nil do
    case Host.run(root, sha, host, opts) do
      :ok ->
        {"ok", [], out, []}

      {:pending, reason, commands} ->
        {"pending-heavy", [], reason, commands}

      {:failed, finding, out} ->
        {"failed", [%{"step" => "host prepush", "finding" => finding}], out, []}
    end
  end

  defp heavy(_root, _sha, _host, {out, []}, _opts), do: {"ok", [], out, []}
  defp heavy(_root, _sha, _host, {out, failed}, _opts), do: {"failed", failed, out, []}

  defp result("ok", verdict, _out), do: {:ok, verdict}

  defp result("pending-heavy", verdict, reason) do
    {:error,
     "hand-back: pending-heavy on merged tree #{verdict["tree"]}: the fast checks passed, the heavy tiers did not run on the host: #{reason}\nFinish them with:\n" <>
       Enum.map_join(verdict["pending"], "\n", &("  " <> &1))}
  end

  defp result(_failed, verdict, out) do
    {:error,
     "hand-back failed on the merged tree:\n" <> Verdicts.describe(verdict) <> "\n\n" <> tail(out)}
  end

  defp repeat(root, dir, head, opts) do
    base = opts[:base] || Base.ref(root)
    run = Keyword.get(opts, :repeat, &repeat_packages/3)

    case run.(dir, tested(root, head, base), base) do
      :ok ->
        {"", []}

      {:ok, flakes} ->
        for flake <- flakes, do: LaneReport.note(root, "base-finding", Repeat.base_line(flake))
        {"", []}

      {:error, text} ->
        {text, [%{"step" => "package_repeat", "finding" => first_line(text)}]}
    end
  end

  defp tested(root, head, base) do
    with {:ok, fork} <- git(root, ["merge-base", base, head]),
         {:ok, diff} <- git(root, ["diff", "--name-only", fork, head]) do
      paths = String.split(diff, "\n", trim: true)

      for package <- PackageSurface.packages(root),
          dir = Path.relative_to(package, root),
          prefix = if(dir == ".", do: "test/", else: dir <> "/test/"),
          Enum.any?(paths, &String.starts_with?(&1, prefix)),
          do: dir
    else
      :error -> []
    end
  end

  defp repeat_packages(_dir, [], _base), do: :ok

  defp repeat_packages(dir, dirs, base) do
    table = Lanes.table(dir)

    env = fn package ->
      if function_exported?(table, :suite_env, 1), do: table.suite_env(package), else: []
    end

    flakes =
      dirs
      |> Enum.group_by(env)
      |> Enum.flat_map(fn {env, group} ->
        Repeat.packages(dir, group, @seeds, base: base, env: env)
      end)

    if flakes == [], do: :ok, else: {:ok, flakes}
  rescue
    error in Mix.Error -> {:error, error.message}
  end

  # The checks' argv: the prepush gate, as `--json` lines; with a loop host
  # its fast checks alone (`testing/FR-1210`).
  defp command(nil), do: ["mix", "gatehouse.run", "prepush", "--json"]
  defp command(host), do: host.fast

  @doc """
  The loop host `handback:` in `.gatehouse.exs` names, by `host:` or by the
  seat `seat:` names in the seats the heavy router reads (`gates/FR-068`):
  `{:ok, %{host:, path:, remote:, fast:}}`, `{:ok, nil}` when none is named,
  or `{:error, reason}`. `mix lagrange.land --prepush` lands from it
  (`coding-loop/FR-649`).
  """
  @spec loop_host(Path.t()) :: {:ok, map() | nil} | {:error, String.t()}
  def loop_host(root) do
    section = Config.section(:handback, root)

    case {section[:host] || seat_host(section[:seat], root), section[:path]} do
      {nil, _path} ->
        {:ok, nil}

      {host, path} when is_binary(host) and is_binary(path) ->
        remote = Keyword.get(section, :remote, "server")
        fast = Keyword.get(section, :fast, @fast)
        {:ok, %{host: ssh_target(root, host), path: path, remote: remote, fast: fast}}

      _other ->
        {:error,
         "hand-back: `handback: [host:]` in .gatehouse.exs needs `path:`, the host's prepush checkout"}
    end
  end

  defp ssh_target(root, host) do
    case Gatehouse.Hosts.target(root, host) do
      {:ok, ssh} ->
        ssh

      {:unknown, line} ->
        unless Gatehouse.Hosts.address?(host), do: Mix.shell().info("hand-back: " <> line)
        host
    end
  end

  defp seat_host(name, root) when is_binary(name) and name != "" do
    Enum.find_value(Remote.seats(root), fn seat -> if seat.name == name, do: seat.host end)
  end

  defp seat_host(_name, _root), do: nil

  defp say_split(_root, nil) do
    Mix.shell().info(
      "hand-back: no loop host in .gatehouse.exs (`handback: [host:]`), so the whole prepush gate runs here and takes this machine's heavy-run slot"
    )
  end

  defp say_split(root, host) do
    tiers = heavy_tiers(root)
    named = if tiers == [], do: "the prepush gate", else: Enum.join(tiers, ", ")
    Mix.shell().info("hand-back: heavy tiers left to #{host.host}: #{named}")
  end

  defp heavy_tiers(root) do
    config = Config.read(root)
    fast = MapSet.new(Gates.steps(:precommit, config), & &1.name)
    for step <- Gates.steps(:prepush, config), step.name not in fast, do: step.name
  end

  defp failed(out, command) do
    steps =
      for line <- String.split(out, "\n"),
          {:ok, %{"status" => status} = row} when status in ["failed", "blocked"] <-
            [JSON.decode(line)],
          name = row["name"] || row["step"],
          do: Map.merge(%{"step" => name, "finding" => first_finding(row["findings"])}, fix(row))

    if steps != [], do: steps, else: [%{"step" => command, "finding" => first_line(out)}]
  end

  defp fix(%{"findings" => [%{"fix" => fix} | _]}) when is_binary(fix), do: %{"fix" => fix}
  defp fix(_row), do: %{}

  defp first_finding([%{"message" => message} = finding | _]) do
    where = Enum.reject([finding["file"], finding["line"]], &is_nil/1)
    prefix = if where == [], do: "", else: Enum.join(where, ":") <> ": "
    prefix <> (message |> String.split("\n") |> hd())
  end

  defp first_finding(_none), do: "no finding printed"

  defp first_line(out) do
    lines = out |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
    Enum.find(lines, List.first(lines, "no output"), &(&1 =~ ~r/error|warning|undefined|fail/i))
  end

  defp tail(out), do: out |> String.split("\n") |> Enum.take(-@tail) |> Enum.join("\n")

  # A `to` the lane's tree holds in part keeps its entries.
  defp clone_dir(from, to) do
    if File.dir?(to),
      do: clone_entries(from, to),
      else: Gatehouse.Clone.copy(from, to, flags: ["-H"])
  end

  defp clone_entries(from, to) do
    File.mkdir_p!(to)

    for entry <- File.ls!(from),
        entry != Slot.name(),
        do: Gatehouse.Clone.copy(Path.join(from, entry), Path.join(to, entry))
  end

  # Mix links a dependency's `priv/`, `include/` or `src/` from
  # `_build/<env>/lib/<app>` by a relative path (`testing/FR-1175`). Each
  # link that dangles in the clone is pointed at the absolute path its twin
  # in the lane's build resolves to; a link that resolves in the merged
  # tree is kept. `Gatehouse.OpenSpec.Warm` repairs a copied build the same way.
  @doc false
  @spec relink(Path.t(), Path.t()) :: :ok
  def relink(build, clone) do
    for link <- Path.wildcard(Path.join(clone, "*/lib/*/*")),
        match?({:ok, _}, :file.read_link(link)),
        not File.exists?(link),
        twin = Path.join(build, Path.relative_to(link, clone)),
        {:ok, target} <- [:file.read_link(twin)],
        resolved = Path.expand(to_string(target), Path.dirname(twin)),
        File.exists?(resolved) do
      File.rm!(link)
      File.ln_s!(resolved, link)
    end

    :ok
  end

  defp git(dir, args) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end

  @doc """
  Runs the hand-back `argv` names (`[--cheap | --quick [--tests]] [--base REF]`) for the
  checkout at `root`, printing the verdict, or raises with the refusal or the failure.
  `--quick` is `Gatehouse.Handback.Quick`, which exits with its own status.
  """
  @spec main([String.t()], Path.t(), keyword()) :: :ok
  def main(argv, root \\ Config.root(), opts \\ []) do
    strict = [base: :string, cheap: :boolean, quick: :boolean, tests: :boolean]
    {parsed, _args} = OptionParser.parse!(argv, strict: strict)
    opts = Keyword.merge(opts, parsed)
    if opts[:quick], do: Quick.main(root, opts), else: verdict(root, opts)
  end

  defp verdict(root, opts) do
    case Report.stoppable(root, fn -> run(root, opts) end) do
      {:ok, verdict} -> Mix.shell().info("hand-back: ok on merged tree #{verdict["tree"]}")
      {:error, message} -> Mix.raise(message)
    end
  end
end
