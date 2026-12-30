defmodule Gatehouse.OpenSpec.LaneNew do
  @moduledoc """
  Creates a lane worktree ready to commit in (`testing/FR-1109`): `git worktree
  add -b lane/NAME DIR BASE`, `deps/` a copy of the shared cache of its lock
  and the dependency builds hard links into theirs (`Gatehouse.OpenSpec.DepsCache`),
  the project's own apps of the invoking checkout's `_build/` (of the host's warm
  build of the base instead where a section's `lane_build/2` keeps one) and its
  `assets/node_modules` cloned in (copy-on-write where the OS allows), `npm ci` in `assets` instead when there
  is no `node_modules` to clone, then the session hook's once-per-lock
  preparation (`testing/FR-1003`) run on it, which also installs the githooks.
  Refuses an existing branch or directory before touching anything. With a
  change, the newest unlanded lane that carries it is the default base, and the
  change is refused after the base's fetch when another branch than the base or a
  landed commit carries it (`Gatehouse.OpenSpec.Carried`, `coding-loop/FR-10011`), then
  claims it for the lane on the claims remote (`coding-loop/FR-241`) and
  creates nothing when the claim is taken or the remote does not answer,
  dropping the claim when the worktree is not added; the tasks of the change
  the loop runs or converged unlanded go to the lane report's `loop_tasks`
  and the output, marked for the lane not to do. The changes a section's
  `lane_changes/2` names for the lane are held to the same, all or none. A
  base on a remote (`REMOTE/BRANCH`) is fetched first and the lane starts at the
  fetched tip; any other base must be a commit some remote holds, and `local`
  starts the lane at the invoking checkout's HEAD. With a predecessor (`:after`), the lane
  starts at the predecessor's fetched tip while the base does not hold it. A kit that is no directory
  creates nothing; else its path is the lane's `lagrange-path` (`create/3`).
  """

  alias Gatehouse.OpenSpec.{DepsCache, IdClaims, Warm}

  @script "priv/claude_plugin/scripts/session-start.sh"
  @name ~r/\A[A-Za-z0-9][A-Za-z0-9._-]*\z/
  @unset ~w(CLAUDE_PROJECT_DIR MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS)

  @doc false
  @spec default_dir(Path.t(), String.t()) :: Path.t()
  def default_dir(root, name) do
    main = main_checkout(root)
    Path.join([Path.dirname(main), Path.basename(main) <> "-wt", name])
  end

  @doc """
  Creates and prepares the worktree for `name` from checkout `root`. Options:
  `:base` (default the upstream of the base branch, else the base branch;
  `local` for this checkout's HEAD), `:dir` (default `default_dir/2`),
  `:branch` (default `lane/NAME`), `:after` (a predecessor lane NAME or BRANCH: the lane starts
  at its tip on the base's remote while the base does not hold it), `:env` (extra environment for the
  preparation), `:change` (the change the lane claims) and `:kit` (the kit checkout,
  expanded against the current directory: refused before anything else when
  it is not a directory, else its absolute path is written to `lagrange-path`
  in the worktree's own git directory before the preparation, which runs with
  it as `LAGRANGE_PATH`, `verification/FR-1300`), and `:no_ready` (true skips
  the readiness check that follows the preparation, `coding-loop/FR-832`), and
  `:account` (the host account that works in the lane: the build is copied and the
  lane prepared as that account, `testing/FR-12277`; `:as` holds the options
  of `Gatehouse.Executable.as/3`).
  A created worktree appends `lane_setup`, the seconds of each stage and
  whether its build was warm (`verification/FR-1352`).
  """
  @spec create(Path.t(), String.t(), keyword()) :: {:ok, Path.t()} | {:error, String.t()}
  def create(root, name, opts \\ []) do
    branch = opts[:branch] || "lane/" <> name
    dir = Path.expand(opts[:dir] || default_dir(root, name))

    kit = opts[:kit] && Path.expand(opts[:kit])
    env = opts[:env] || []
    as = opts[:account] && {opts[:account], opts[:as] || []}

    with :ok <- check_kit(kit),
         :ok <- check_name(name),
         {:ok, changes} <- changes(root, name, opts[:change]),
         base = opts[:base] || continued(root, changes) || default_base(root),
         :ok <- make_room(root),
         :ok <- check_free(root, branch, dir),
         {:ok, from} <- base(root, base),
         {:ok, from} <- after_base(root, from, opts[:after]),
         :ok <- carried(root, branch, changes, base),
         :ok <- claim(root, branch, changes),
         {:ok, worktree_s} <-
           timed(fn -> root |> add(branch, dir, from) |> unclaim(root, changes) end),
         :ok <- writable(dir, as),
         :ok <- loop_tasks(root, dir, changes),
         {pool_ms, pooled?} = :timer.tc(fn -> !as and pooled(root, dir) end, :millisecond),
         warm? = pooled? or warm?(root, dir),
         {:ok, copy_s} <-
           timed(fn ->
             with :ok <- if(pooled?, do: :ok, else: warm(root, dir, env, as)),
                  :ok <- write_kit(dir, kit),
                  do: node_modules(root, dir, env)
           end) do
      {hook_s, prepared} = :timer.tc(fn -> prepare(dir, env, as) end, :millisecond)
      copy_s = copy_s + pool_ms / 1000
      stages = %{"worktree_s" => worktree_s, "copy_s" => copy_s, "hook_s" => hook_s / 1000}
      setup(root, name, stages, %{"warm" => warm?, "pool" => pooled?})

      with {:ok, ^dir} <- prepared,
           :ok <- if(opts[:no_ready] || seat_ready?(dir, env), do: :ok, else: ready(dir, env)) do
        DepsCache.link(dir)
        DepsCache.gc(dir)
        {:ok, dir}
      end
    end
  end

  # `coding-loop/FR-2128`: a seat reads its own dependencies, never the lane's.
  defp seat_ready?(dir, env),
    do: Gatehouse.Executable.seat_built?(mix_in(env) || "mix") and DepsCache.cached?(dir)

  # `coding-loop/FR-832`: the prepared lane's dependencies match its lock, fetched once if not.
  defp ready(dir, env) do
    run =
      Gatehouse.Config.override(:ready_cmd) ||
        fn [exe | args], cd, run_env ->
          System.cmd(exe, args,
            cd: cd,
            env: Enum.map(@unset, &{&1, nil}) ++ run_env ++ env,
            stderr_to_stdout: true
          )
        end

    case Gatehouse.OpenSpec.WorktreeReady.check(dir, cmd: run, build: false) do
      :ok -> :ok
      {:refused, :not_ready, line} -> {:error, "#{dir} was created but is not ready:\n" <> line}
    end
  end

  defp timed(stage) do
    case :timer.tc(stage, :millisecond) do
      {ms, :ok} -> {:ok, ms / 1000}
      {_ms, error} -> error
    end
  end

  # verification/FR-1352: a failed write is a note; the lane stands.
  defp setup(root, name, stages, flags) do
    data =
      stages
      |> Map.merge(flags)
      |> Map.merge(%{
        "lane" => Gatehouse.Events.key(name),
        "total_s" => Float.round(Enum.sum(Map.values(stages)), 3)
      })

    case Gatehouse.Events.append(root, "lane_setup", data, source: "lane.new") do
      :ok -> :ok
      {:error, line} -> IO.puts(:stderr, "gatehouse.lane.new: " <> line)
    end
  end

  # Below the prepush floor of `Gatehouse.Disk`, the worktrees whose work the
  # base holds go first (`testing/FR-1341`). It never refuses the lane.
  defp make_room(root) do
    case Gatehouse.Disk.status(:prepush, root: root) do
      {:environment, :disk, line} ->
        Mix.shell().info(line)
        report = fn text -> Mix.shell().info(text) end
        %{freed: freed} = Gatehouse.Worktrees.Prune.run(root, report: report)
        Mix.shell().info("freed #{Gatehouse.Disk.size(freed)} before creating the lane")

      _ ->
        :ok
    end

    :ok
  end

  defp default_base(root) do
    base = Gatehouse.Base.ref(root)

    case git(root, ["rev-parse", "--abbrev-ref", "--symbolic-full-name", base <> "@{upstream}"]) do
      {out, 0} -> String.trim(out)
      _ -> base
    end
  end

  # testing/FR-12277
  defp writable(_dir, nil), do: :ok

  defp writable(dir, {account, cfg}) do
    {store, 0} = git(dir, ["rev-parse", "--path-format=absolute", "--git-path", "objects"])
    store = String.trim(store)

    if not writes?(store, account, cfg),
      do:
        IO.puts(
          :stderr,
          "gatehouse.lane.new: #{account} cannot write #{store}, so it cannot commit in #{dir}"
        )

    if writes?(dir, account, cfg),
      do: :ok,
      else:
        {:error,
         "#{dir} was created but #{account} cannot write it\n" <>
           "fix: give its parent directory a group both accounts are in and the setgid bit, " <>
           "and run this command with umask 002"}
  end

  defp writes?(path, account, cfg) do
    {cmd, args} = Gatehouse.Executable.as(account, ["test", "-w", path], cfg)
    match?({_, 0}, System.cmd(cmd, args, stderr_to_stdout: true))
  end

  defp check_kit(nil), do: :ok

  defp check_kit(kit) do
    if File.dir?(kit),
      do: :ok,
      else: {:error, "--kit #{kit} is not a directory; nothing created"}
  end

  defp write_kit(_dir, nil), do: :ok

  defp write_kit(dir, kit) do
    {git_dir, 0} = git(dir, ["rev-parse", "--path-format=absolute", "--git-dir"])
    File.write!(Path.join(String.trim(git_dir), "lagrange-path"), kit <> "\n")
  end

  defp check_name(name) do
    if Regex.match?(@name, name),
      do: :ok,
      else: {:error, "#{inspect(name)} is not a lane name: use letters, digits, `.`, `_` and `-`"}
  end

  defp check_free(root, branch, dir) do
    cond do
      File.exists?(dir) ->
        {:error, "#{dir} already exists; pick another name or --dir"}

      match?({_, 0}, git(root, ["show-ref", "--verify", "--quiet", "refs/heads/" <> branch])) ->
        {:error, "branch #{branch} already exists; pick another name or delete the branch"}

      true ->
        :ok
    end
  end

  defp changes(root, name, change) do
    with section when section != nil <- extension(root, :lane_changes, 2),
         {:ok, queued} <- section.lane_changes(root, name) do
      {:ok, Enum.uniq(List.wrap(change) ++ queued)}
    else
      nil -> {:ok, List.wrap(change)}
      {:error, text} -> {:error, text <> "; nothing created"}
    end
  end

  # A change handed back on an unlanded lane goes on from that lane's newest tip.
  defp continued(root, changes) do
    changes
    |> Enum.flat_map(&Gatehouse.OpenSpec.Carried.of(root, &1))
    |> Enum.filter(&Map.has_key?(&1, :branch))
    |> List.last()
    |> then(&(&1 && "origin/" <> &1.branch))
  end

  # The lane the new one starts from carries the change by design.
  defp carried(root, branch, changes, base) do
    Enum.find_value(changes, :ok, &carried_by_other(root, branch, &1, base))
  end

  defp carried_by_other(root, branch, change, base) do
    found =
      for carrier <- Gatehouse.OpenSpec.Carried.of(root, change, except: branch),
          base not in [carrier[:branch], "origin/#{carrier[:branch]}"],
          do: carrier

    case found do
      [] -> nil
      found -> {:error, Gatehouse.OpenSpec.Carried.refusal(change, found) <> "\nnothing created"}
    end
  end

  defp claim(root, branch, changes) do
    Enum.reduce_while(changes, :ok, fn change, :ok ->
      case claim_one(root, branch, change) do
        :ok -> {:cont, :ok}
        refused -> {:halt, unclaim(refused, root, Enum.take_while(changes, &(&1 != change)))}
      end
    end)
  end

  defp claim_one(root, branch, change) do
    case extension(root, :lane_claim, 3) do
      nil -> ref_claim(root, branch, change)
      section -> section_claim(section, root, branch, change)
    end
  end

  # `coding-loop/FR-403`: the configured section that answers `fun`.
  defp extension(root, fun, arity) do
    Enum.find(
      Gatehouse.Config.get(:extensions, [], root),
      &(Code.ensure_loaded?(&1) and function_exported?(&1, fun, arity))
    )
  end

  defp section_claim(section, root, branch, change) do
    with {:error, text} <- section.lane_claim(root, change, branch),
         do: {:error, text <> "; nothing created"}
  end

  defp ref_claim(root, branch, change) do
    with remote when is_binary(remote) <- IdClaims.remote(root),
         :taken <- IdClaims.claim(root, remote, change, branch, "refs/claims/") do
      holder = IdClaims.holder(root, remote, change, "refs/claims/") || "an unknown holder"
      {:error, "#{change} is claimed by #{holder}; nothing created"}
    else
      nil -> :ok
      :ok -> :ok
      :error -> {:error, "no claim taken: remote did not answer; nothing created"}
    end
  end

  # `coding-loop/FR-241`: the tasks of the change the loop runs go to the lane's brief.
  defp loop_tasks(root, dir, changes) do
    with section when section != nil <- extension(root, :loop_tasks, 2),
         [_ | _] = lines <- Enum.flat_map(changes, &section.loop_tasks(dir, &1)) do
      Gatehouse.LaneReport.write(dir, %{"loop_tasks" => lines})
      Mix.shell().info(Enum.join(["the loop runs these; do not do them:" | lines], "\n  "))
    end

    :ok
  end

  defp unclaim(:ok, _root, _changes), do: :ok

  defp unclaim(error, root, changes) do
    if remote = changes != [] && IdClaims.remote(root),
      do: Enum.each(changes, &IdClaims.release(root, remote, &1, "refs/claims/"))

    error
  end

  # A continuation starts at its predecessor's pushed tip until the base holds it.
  defp after_base(_root, from, nil), do: {:ok, from}

  defp after_base(root, from, pred) do
    branch = if String.contains?(pred, "/"), do: pred, else: "lane/" <> pred

    with {:ok, tip} <- base(root, remote_of(root, from) <> "/" <> branch) do
      case git(root, ["merge-base", "--is-ancestor", tip, from]) do
        {_, 0} -> {:ok, from}
        _ -> {:ok, tip}
      end
    end
  end

  defp remote_of(root, from) do
    with [remote, _] <- String.split(from, "/", parts: 2),
         {_, 0} <- git(root, ["remote", "get-url", remote]),
         do: remote,
         else: (_ -> "origin")
  end

  defp base(_root, "local"), do: {:ok, "HEAD"}

  defp base(root, base) do
    with [remote, branch] <- String.split(base, "/", parts: 2),
         {_, 0} <- git(root, ["remote", "get-url", remote]) do
      fetch(root, remote, branch, base)
    else
      _ -> held(root, base)
    end
  end

  defp fetch(root, remote, branch, base) do
    case git(root, ["fetch", "-q", remote, "+refs/heads/#{branch}:refs/remotes/#{base}"]) do
      {_, 0} ->
        {:ok, base}

      {out, _} ->
        {:error,
         "could not fetch #{branch} from #{remote}; nothing created:\n" <>
           String.trim(out) <>
           "\nfix: make `git -C #{root} fetch #{remote} #{branch}` succeed, " <>
           "or pass --base local to start from this checkout's HEAD"}
    end
  end

  defp held(root, base) do
    with {remotes, 0} when remotes != "" <- git(root, ["remote"]),
         {sha, 0} <- git(root, ["rev-parse", "--verify", "-q", base <> "^{commit}"]),
         {"", 0} <-
           git(root, ["for-each-ref", "--count=1", "--contains", String.trim(sha), "refs/remotes"]) do
      {:error,
       "#{base} is a commit no remote holds, and a lane starts from the mirror; nothing created\n" <>
         "fix: push it, start from a remote branch such as origin/main, " <>
         "or pass --base local to start from this checkout's HEAD"}
    else
      _ -> {:ok, base}
    end
  end

  defp add(root, branch, dir, base) do
    File.mkdir_p!(Path.dirname(dir))

    case git(root, ["worktree", "add", "-q", "-b", branch, dir, base]) do
      {_, 0} -> :ok
      {out, _} -> {:error, "git worktree add failed:\n" <> String.trim(out)}
    end
  end

  # `coding-loop/FR-446`: the host's warm build of the base, when a section keeps one.
  defp pooled(root, dir) do
    case extension(root, :lane_build, 2) do
      nil -> false
      section -> section.lane_build(root, dir) == true
    end
  end

  # The lane's `deps/` and `_build/` from the checkout's (`testing/FR-1339`): warmed when
  # the lane's `mix.lock` equals the checkout's, cloned (`testing/FR-1109`) when it differs,
  # for `deps.get` to bring to the lock. A refused warm step is a note on stderr; the lane
  # is still made.
  defp warm?(root, dir),
    do:
      File.dir?(Path.join(root, "_build")) and
        File.read(Path.join(root, "mix.lock")) == File.read(Path.join(dir, "mix.lock"))

  defp warm(root, dir, env, as) do
    if warm?(root, dir) do
      case Gatehouse.OpenSpec.Warm.warm(dir, from: root, env: env, mix: mix_in(env), as: as) do
        {:ok, _} -> :ok
        {:error, message} -> IO.puts(:stderr, "gatehouse.lane.new: " <> message)
      end
    else
      clone_in(root, dir, as)
    end

    :ok
  end

  defp mix_in(env) do
    with {_, path} <- List.keyfind(env, "PATH", 0) do
      path |> String.split(":") |> Enum.map(&Path.join(&1, "mix")) |> Enum.find(&File.regular?/1)
    end
  end

  @doc """
  Clones `root`'s `deps/` and `_build/` into `dir`, and those of each
  Mix project two levels below `dir` that `root` holds too, replacing what
  `dir` had there. A cloned Elixir manifest of a project under `root`
  names the same project under `dir` (`testing/FR-9176`). An
  account's own build root (`_build/as-USER`) is never cloned: its files
  belong to that account, and another account that builds there fails on
  "not owner" (`testing/FR-9178`). With `as`, an `{account, cfg}` of
  `Gatehouse.Executable.as/3`, that account owns the copies and the manifests.
  """
  @spec clone_in(Path.t(), Path.t(), {String.t(), keyword()} | nil) :: :ok
  def clone_in(root, dir, as \\ nil) do
    for rel <- ["" | packages(root, dir)],
        name <- ~w(deps _build),
        from = Path.join([root, rel, name]),
        File.dir?(from) do
      to = Path.join([dir, rel, name])
      key = same_lock(Path.join(root, rel), Path.join(dir, rel))

      if name == "_build" do
        File.rm_rf!(to)

        shared =
          key != nil and DepsCache.cached?(Path.join(dir, rel)) and
            {key, dep_apps(Path.join([dir, rel, "deps"]))}

        :ok = copy_build(from, to, shared, as)
        rebase(to, Path.join(root, rel), Path.join(dir, rel), as)
      else
        with true <- key != nil, {:ok, _} <- DepsCache.link(Path.join(dir, rel), from) do
          :ok
        else
          _ ->
            File.rm_rf!(to)
            :ok = copy(from, to, as)
        end
      end
    end

    :ok
  end

  # testing/FR-1109: the lock key both checkouts share, or nil.
  defp same_lock(root, dir) do
    key = DepsCache.key(dir)
    if key != nil and key == DepsCache.key(root), do: key
  end

  # Each dependency directly under `deps`; a path dependency inside one (a package of
  # its own tree) records this worktree's sources in its build and is copied.
  defp dep_apps(deps) do
    case File.ls(deps) do
      {:ok, names} -> names
      {:error, _} -> []
    end
  end

  # testing/FR-1109: a dependency app's files are hard links into the build cache of the
  # lock; the project's own apps, and every app when the locks differ, are copied.
  defp copy_build(from, to, shared, as) do
    File.mkdir_p!(to)

    from
    |> File.ls!()
    |> Enum.reject(&String.starts_with?(&1, "as-"))
    |> Enum.find_value(:ok, fn name ->
      with :ok <- copy_env(Path.join(from, name), Path.join(to, name), name, shared, as), do: nil
    end)
  end

  defp copy_env(from, to, env, {key, deps}, as) do
    if File.dir?(Path.join(from, "lib")) do
      linked = DepsCache.link_libs(Path.join(from, "lib"), Path.join(to, "lib"), deps, key, env)

      from
      |> File.ls!()
      |> Enum.flat_map(fn
        "lib" -> for app <- File.ls!(Path.join(from, "lib")), app not in linked, do: "lib/" <> app
        other -> [other]
      end)
      |> Enum.find_value(:ok, fn rel ->
        File.mkdir_p!(Path.dirname(Path.join(to, rel)))
        with :ok <- copy(Path.join(from, rel), Path.join(to, rel), as), do: nil
      end)
    else
      copy(from, to, as)
    end
  end

  defp copy_env(from, to, _env, _unshared, as), do: copy(from, to, as)

  @place ~r/__DIR__|__ENV__\.file|File\.cwd|embed_templates/

  # Mix 1.20's Elixir manifest (version 35). A source that read a moved compile-time config
  # value through `compile_env`, or names its own place (`@place`), is marked changed, so the
  # lane compiles it with its own. A
  # config equal to the source's is recorded at the lane's mtime: Mix compares a config only
  # when it is newer, and a config holding a regex never compares equal.
  defp rebase(build, from, to, as) do
    manifests =
      for manifest <-
            Path.wildcard(Path.join(build, "*/lib/*/.mix/compile.elixir"), match_dot: true),
          {:ok, %File.Stat{mtime: mtime}} <- [File.stat(manifest, time: :posix)],
          {:ok, term} <- [read_term(manifest)],
          do: {manifest, mtime, term}

    prefixes = Enum.uniq([from, Warm.physical(from) | compiled_in(manifests, to)])
    config_mtime = config_mtime(from, to)
    to = Warm.physical(to)

    staged =
      for {manifest, mtime, term} <- manifests do
        term = rebase_term(term, prefixes, to)
        term = put_elem(term, 9, max(elem(term, 9), config_mtime))
        file = if as, do: manifest <> ".lane", else: manifest
        File.write!(file, :erlang.term_to_binary(term, [:compressed]))
        File.touch!(file, mtime)
        file
      end

    staged = if(as, do: staged, else: []) ++ name_sources(manifests, prefixes, to, as)
    if as, do: staged |> Enum.chunk_every(500) |> Enum.each(&own(&1, as))
  end

  # ⚠️ `Gatehouse.StepKey` keys a step on the file `module_info(:compile)[:source]` names, so a
  # copied beam names the lane's. A renamed copy leaves a hard link's other names as they were.
  defp name_sources(manifests, prefixes, to, as) do
    beams =
      for {manifest, _mtime, term} <- manifests,
          cwd = move(elem(term, 6), prefixes, to),
          not String.contains?(cwd, "/deps/"),
          ebin = manifest |> Path.dirname() |> Path.dirname() |> Path.join("ebin"),
          {module, record} <- elem(term, 1),
          [path | _] <- [elem(record, 2)],
          do: {Path.join(ebin, "#{module}.beam"), cwd, path}

    name = fn source, cwd, path ->
      dep = Path.join([to, "deps", source |> String.split("/deps/", parts: 2) |> List.last()])

      cond do
        String.ends_with?(source, "/" <> path) -> Path.join(cwd, path)
        File.regular?(dep) -> dep
        true -> move(source, prefixes, to)
      end
    end

    beams
    |> Task.async_stream(fn {beam, cwd, path} -> name_source(beam, &name.(&1, cwd, path), as) end,
      ordered: false,
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, staged} -> staged end)
  end

  defp name_source(beam, name, as) do
    with {:ok, info} <- Gatehouse.CodePath.compile_info(beam),
         {:ok, _module, chunks} <- :beam_lib.all_chunks(String.to_charlist(beam)),
         source = to_string(info[:source]),
         named = name.(source),
         true <- named != source,
         {:ok, %File.Stat{mtime: mtime}} <- File.stat(beam, time: :posix) do
      info = Keyword.put(info, :source, String.to_charlist(named))
      chunks = List.keyreplace(chunks, ~c"CInf", 0, {~c"CInf", :erlang.term_to_binary(info)})
      {:ok, binary} = :beam_lib.build_module(chunks)
      File.write!(beam <> ".lane", binary)
      File.touch!(beam <> ".lane", mtime)
      unless as, do: File.rename!(beam <> ".lane", beam)
      if as, do: [beam <> ".lane"], else: []
    else
      _ -> []
    end
  end

  # Only its owner may set a file's time, so the account replaces each file by a copy of its own.
  defp own(staged, {account, cfg}) do
    script =
      ~S(for f; do cp -p -- "$f" "$f.own" && mv -f -- "$f.own" "${f%.lane}" || exit 1; done)

    {cmd, args} = Gatehouse.Executable.as(account, ["sh", "-c", script, "own" | staged], cfg)
    {_, 0} = System.cmd(cmd, args, stderr_to_stdout: true)
    Enum.each(staged, &File.rm!/1)
  end

  defp config_mtime(from, to) do
    names = config_files(to)

    if names != nil and names == config_files(from) and
         Enum.all?(names, &(File.read(Path.join(from, &1)) == File.read(Path.join(to, &1)))) do
      mtimes =
        for name <- names,
            {:ok, %File.Stat{mtime: mtime}} <- [File.stat(Path.join(to, name), time: :posix)],
            do: mtime

      Enum.max(mtimes, fn -> 0 end)
    else
      0
    end
  end

  # ⚠️ No `--modified`: it reads every tracked file once the index's stats are stale.
  defp config_files(root) do
    case git(root, ~w(ls-files -z --cached --others --exclude-standard -- config)) do
      {out, 0} ->
        files =
          out |> String.split(<<0>>, trim: true) |> Enum.filter(&(Path.extname(&1) == ".exs"))

        ["mix.lock" | files |> Enum.uniq() |> Enum.sort()]

      _ ->
        nil
    end
  end

  defp rebase_term(term, prefixes, to) do
    moved =
      for {app, env} <- elem(term, 7).config,
          {key, value} <- env,
          move(value, prefixes, to) != value,
          do: {app, key}

    read? = fn
      {app, [key | _], _} -> {app, key} in moved
      _ -> false
    end

    cwd = move(elem(term, 6), prefixes, to)

    placed? = fn path ->
      with true <- cwd != elem(term, 6),
           {:ok, text} <- File.read(Path.join(cwd, path)),
           do: text =~ @place,
           else: (_ -> false)
    end

    sources =
      :maps.map(
        fn path, source ->
          if Enum.any?(elem(source, 7), read?) or placed?.(path),
            do: put_elem(source, 1, -1),
            else: source
        end,
        elem(term, 2)
      )

    term |> put_elem(2, sources) |> move(prefixes, to)
  end

  # A seed cloned from another checkout keeps the directories it was compiled in: its own
  # project's, and the one each dependency under `deps/` was.
  defp compiled_in(manifests, project) do
    app =
      with {:ok, text} <- File.read(Path.join(project, "mix.exs")),
           [_, app] <- Regex.run(~r/\bapp:\s*:(\w+)/, text),
           do: app

    for {manifest, _mtime, term} <- manifests,
        root <- [compiled_root(elem(term, 6), manifest, app)],
        is_binary(root),
        do: root
  end

  defp compiled_root(cwd, manifest, app) do
    case Regex.run(~r{\A(.+?)/deps/}, cwd) do
      [_, root] -> root
      nil -> if manifest |> Path.dirname() |> Path.dirname() |> Path.basename() == app, do: cwd
    end
  end

  defp read_term(path) do
    case path |> File.read!() |> :erlang.binary_to_term() do
      {35, _, sources, _, _, _, cwd, %{config: _}, _, _, _} = term
      when is_map(sources) and is_binary(cwd) ->
        {:ok, term}

      _ ->
        :error
    end
  rescue
    ArgumentError -> :error
  end

  defp move(path, prefixes, to) when is_binary(path) do
    case Enum.find(prefixes, &(path == &1 or String.starts_with?(path, &1 <> "/"))) do
      nil -> path
      prefix -> to <> String.replace_prefix(path, prefix, "")
    end
  end

  defp move([head | tail], prefixes, to),
    do: [move(head, prefixes, to) | move(tail, prefixes, to)]

  defp move(tuple, prefixes, to) when is_tuple(tuple),
    do: tuple |> Tuple.to_list() |> move(prefixes, to) |> List.to_tuple()

  defp move(map, prefixes, to) when is_map(map),
    do: :maps.map(fn _key, value -> move(value, prefixes, to) end, map)

  defp move(other, _prefixes, _to), do: other

  defp packages(root, dir) do
    for mix_exs <- Path.wildcard(Path.join(dir, "*/*/mix.exs")),
        rel = mix_exs |> Path.dirname() |> Path.relative_to(dir),
        not String.starts_with?(rel, ["deps/", "_build/"]),
        File.dir?(Path.join(root, rel)),
        do: rel
  end

  @doc """
  Gives the worktree `dir` the `assets/node_modules` its gates need: a
  clone of `root`'s when it has one, else `npm ci` in `assets` when `dir`
  holds a `package-lock.json`. Never fails: a missing `npm`, a failed
  install or a failed clone is a note on stderr. The clone replaces the
  old directory whole or not at all (`testing/FR-2068`).
  """
  @spec node_modules(Path.t(), Path.t(), [{String.t(), String.t()}]) :: :ok
  def node_modules(root, dir, env \\ []) do
    source = Path.join(root, "assets/node_modules")
    target = Path.join(dir, "assets/node_modules")
    assets = Path.join(dir, "assets")

    cond do
      File.dir?(source) and File.dir?(assets) ->
        replace(source, target)

      File.regular?(Path.join(assets, "package-lock.json")) ->
        npm_ci(assets, env)

      true ->
        :ok
    end
  end

  defp npm_ci(assets, env) do
    case System.shell("npm ci", cd: assets, env: env, stderr_to_stdout: true) do
      {_, 0} -> :ok
      {_, 127} -> IO.puts(:stderr, "note: npm is not installed; #{assets} has no node_modules")
      {out, _} -> IO.puts(:stderr, "note: npm ci failed in #{assets}:\n" <> String.trim(out))
    end
  end

  defp replace(source, target) do
    id = "#{System.pid()}-#{System.unique_integer([:positive])}"
    staged = "#{target}.new-#{id}"
    old = "#{target}.old-#{id}"

    with :ok <- copy(source, staged, nil),
         :ok <- move_aside(target, old) do
      case File.rename(staged, target) do
        :ok -> :ok
        {:error, :eexist} -> :ok
        {:error, reason} -> note(target, :file.format_error(reason))
      end
    else
      {:error, reason} -> note(target, reason)
    end

    File.rm_rf(staged)
    File.rm_rf(old)
    :ok
  end

  defp move_aside(target, old) do
    case File.rename(target, old) do
      :ok -> :ok
      {:error, :enoent} -> :ok
      {:error, reason} -> {:error, :file.format_error(reason)}
    end
  end

  defp note(target, reason),
    do: IO.puts(:stderr, "note: #{target} was not replaced: #{reason}")

  defp copy(source, target, as) do
    case Gatehouse.Clone.copy(source, target, flags: ["-H"], as: as) do
      {_, 0} -> :ok
      {out, _} -> {:error, String.trim(out)}
    end
  end

  defp prepare(dir, env, as) do
    script = Application.app_dir(:gatehouse_openspec, @script)
    input = JSON.encode!(%{hook_event_name: "SessionStart", cwd: dir})
    argv = ["sh", "-c", ~S(printf '%s' "$1" | "$0"), script, input]
    env = [{"GATEHOUSE_PREPARE_WAIT", "86400"} | env]

    {[cmd | args], env} =
      case as do
        nil -> {argv, Enum.map(@unset, &{&1, nil}) ++ env}
        {account, cfg} -> {as_account(account, cfg, dir, env, argv), []}
      end

    {out, status} = System.cmd(cmd, args, env: env, stderr_to_stdout: true)

    case context(out) do
      nil when status == 0 -> {:ok, dir}
      text -> {:error, "#{dir} was created but not prepared:\n" <> (text || out)}
    end
  end

  # `lagrange-as` resets the environment, and git refuses a worktree of another owner unless told.
  defp as_account(account, cfg, dir, env, argv) do
    safe = [
      {"GIT_CONFIG_COUNT", "1"},
      {"GIT_CONFIG_KEY_0", "safe.directory"},
      {"GIT_CONFIG_VALUE_0", dir}
    ]

    set = for {name, value} <- safe ++ env, is_binary(value), do: "#{name}=#{value}"
    {cmd, args} = Gatehouse.Executable.as(account, ["env" | set] ++ argv, cfg)
    [cmd | args]
  end

  defp context(out) do
    with {:ok, %{"hookSpecificOutput" => %{"additionalContext" => text}}} <- JSON.decode(out),
         do: text,
         else: (_ -> nil)
  end

  defp main_checkout(root) do
    {common, 0} = git(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"])
    common |> String.trim() |> Path.dirname()
  end

  defp git(root, args), do: System.cmd("git", ["-C", root | args], stderr_to_stdout: true)
end
