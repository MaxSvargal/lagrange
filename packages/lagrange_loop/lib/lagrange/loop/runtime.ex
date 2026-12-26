defmodule Lagrange.Loop.Runtime do
  @moduledoc """
  The Lagrange code the watch runs (`coding-loop/FR-10244`, `coding-loop/FR-10245`,
  `coding-loop/FR-10246`). A watch whose unit runs a runtime copy
  (`LAGRANGE_PATH`) moves, when its checkout's `mix.lock` pins other Lagrange
  code, to a copy of the pinned commit beside it with its own build root
  seeded from the running one by reflink, compiles it, points its unit's
  drop-in at both and keeps no copies but the new one, the running one and
  those a live process holds (`hold/2`). Each
  tick records one `runtime` event when the running commit, the base's pin or
  the loop's settings change; while the running commit and the pin stay apart
  over 30 minutes one `runtime-lag` item asks the orchestrator.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, Git, HostProfile, Inbox, NextBuild, Pin, PrivateBuild, ServiceUnit}
  alias Lagrange.Loop.Store.Event

  @lag_s 1800
  @key "runtime-lag"

  @doc """
  The runtime copy the watch in `root` runs: `LAGRANGE_PATH` of `env` when
  its name is the checkout's followed by a commit, as `switch/2` names it;
  nil for any other framework checkout.
  """
  @spec copy(Path.t(), map()) :: Path.t() | nil
  def copy(root, env \\ Lagrange.Env.all()) do
    with dir when is_binary(dir) <- env["LAGRANGE_PATH"],
         true <-
           Regex.match?(~r/^#{Regex.escape(slug(root))}-[0-9a-f]{7,40}$/, Path.basename(dir)),
         do: dir,
         else: (_ -> nil)
  end

  @doc "The commit of the runtime copy `dir`, or nil when it is no git checkout of its own."
  @spec commit(Path.t()) :: String.t() | nil
  def commit(dir) do
    if File.exists?(Path.join(dir, ".git")), do: Git.commit(dir, "HEAD")
  end

  @doc """
  Whether the watch in `root` runs, or is declared to run, a runtime copy:
  its `LAGRANGE_PATH` is one (`copy/2`), or its unit has the drop-in
  `60-<checkout>-runtime.conf` (`coding-loop/FR-10316`). Options as `switch/2`.
  """
  @spec runs_copy?(Path.t(), keyword()) :: boolean()
  def runs_copy?(root, opts \\ []) do
    env = opts[:env] || Lagrange.Env.all()

    not declared?(root, opts) and
      (copy(root, env) != nil or File.exists?(dropin(root, env, opts)))
  end

  @doc """
  Whether the watch in `root` runs the Lagrange its host row declares
  (`runtime:`, which the loop_host role builds in
  `~/.local/share/lagrange/<checkout>/src`). The host sets that commit, so it
  is not compared with the pin and no `switch/2` moves it (`coding-loop/FR-2258`).
  Options as `switch/2`.
  """
  @spec declared?(Path.t(), keyword()) :: boolean()
  def declared?(root, opts \\ []) do
    env = opts[:env] || Lagrange.Env.all()
    env["LAGRANGE_PATH"] == Path.join([share(env), slug(root), "src"])
  end

  @doc """
  Moves the unit of the watch in `root` to a runtime copy of the commit
  `root`'s `mix.lock` pins: `:ok` or `{:error, output}`. The first copy goes
  to `~/.local/share/lagrange`, later ones beside the running copy. The copy
  is a clone whose branches follow its origin's, so `mix lagrange.upgrade`
  can fetch and find a ref in it (`coding-loop/FR-10315`). After `deps.get`,
  `compile` and `lagrange.loop migrate` with the copy, the drop-in of the
  unit the watch runs in is rewritten and its effective environment read
  back (`coding-loop/FR-10317`); every copy but the new one, the running one and
  those a live process holds is removed whether the switch succeeds or not (`coding-loop/FR-10319`). Options:
  `:env` (default the system's), `:elixir_lib` (the toolchain,
  `ServiceUnit.mix/1`), `:path` (where `systemctl` is found, default `PATH`)
  and `:unit` (default the unit in `/proc/self/cgroup`, else the checkout's).
  """
  @spec switch(Path.t(), keyword()) :: :ok | {:error, String.t()}
  def switch(root, opts \\ []) do
    env = opts[:env] || Lagrange.Env.all()
    running = copy(root, env)

    with {:ok, {_url, _sha, copy} = to} <- pinned(root, root, env) do
      result = switched(root, to, env, opts)
      keep = if result == :ok, do: [copy, running], else: [running]
      prune(Path.dirname(copy), slug(root), keep)
      result
    end
  end

  @doc """
  Builds the runtime copy `switch/2` would move the watch in `root` to, for
  the `mix.lock` of `at`, the next checkout of `root`, whose paths in the build
  root then name `root`. `:ok` at once for a watch on no copy, and for the copy
  that runs now, whose build the switch brings up to date. Options as `switch/2`.
  """
  @spec prepare(Path.t(), Path.t(), keyword()) :: :ok | {:error, String.t()}
  def prepare(root, at, opts \\ []) do
    env = opts[:env] || Lagrange.Env.all()

    with true <- runs_copy?(root, opts),
         {:ok, {_url, _sha, copy} = to} <- pinned(root, at, env),
         true <- copy != copy(root, env),
         {:ok, _mix, _run_env} <- built(root, at, to, env, opts) do
      PrivateBuild.repoint(copy <> ".build", copy <> ".build")
      NextBuild.relocate(copy <> ".build", [at], root)
    else
      false -> :ok
      error -> error
    end
  end

  # The url, commit and path of the copy `root` runs for the lock of `at`.
  defp pinned(root, at, env) do
    case Pin.git(text(File.read(Path.join(at, "mix.lock"))), "lagrange") do
      nil ->
        {:error, "mix.lock pins no git lagrange"}

      {url, sha} ->
        running = copy(root, env)
        share = if running, do: Path.dirname(running), else: share(env)
        {:ok, {url, sha, Path.join(share, "#{slug(root)}-#{String.slice(sha, 0, 10)}")}}
    end
  end

  @doc "Keeps the copy this process runs from through every `switch/2` until the process ends."
  @spec hold(Path.t(), map()) :: :ok
  def hold(root, env \\ Lagrange.Env.all()) do
    with dir when is_binary(dir) <- copy(root, env),
         do: File.touch(Path.join([dir, ".git", "live-" <> System.pid()]))

    :ok
  end

  defp held?(copy) do
    [copy, ".git", "live-*"]
    |> Path.join()
    |> Path.wildcard()
    |> Enum.any?(fn mark ->
      "live-" <> pid = Path.basename(mark)
      Gatehouse.Quiet.alive?(pid)
    end)
  end

  defp switched(root, to, env, opts) do
    with {:ok, mix, run_env} <- built(root, root, to, env, opts),
         :ok <- cmd(mix, ["lagrange.loop", "migrate"], cd: root, env: run_env),
         do: pointed(root, env, run_env, opts)
  end

  # The copy and its build root, compiled for the checkout `at`.
  defp built(root, at, {url, sha, copy}, env, opts) do
    build = copy <> ".build"

    with :ok <- copied(copy, url, sha),
         :ok <- seeded(env["MIX_BUILD_ROOT"] || Path.join(root, "_build"), build),
         {:ok, mix} <- ServiceUnit.mix(opts[:elixir_lib] || to_string(:code.lib_dir(:elixir))),
         run_env = [{"LAGRANGE_PATH", copy}, {"MIX_BUILD_ROOT", build}],
         :ok <- cmd(mix, ["deps.get"], cd: at, env: run_env),
         :ok <- intact(build, env["MIX_DEPS_PATH"] || Path.join(at, "deps")),
         :ok <- cmd(mix, ["compile"], cd: at, env: run_env),
         do: {:ok, mix, run_env}
  end

  defp share(env),
    do: Path.join(env["HOME"] || System.user_home!(), ".local/share/lagrange")

  defp copied(copy, url, sha) do
    tmp = copy <> ".tmp"

    if commit(copy) == sha do
      :ok
    else
      File.rm_rf!(tmp)
      File.mkdir_p!(tmp)

      with :ok <- cmd("git", ["init", "-q"], cd: tmp),
           :ok <- cmd("git", ["remote", "add", "origin", url], cd: tmp),
           :ok <-
             cmd("git", ["config", "remote.origin.fetch", "+refs/heads/*:refs/heads/*"], cd: tmp),
           :ok <- cmd("git", ["fetch", "-q", "--update-head-ok", "--tags", "origin"], cd: tmp),
           :ok <- fetched(tmp, sha),
           :ok <- cmd("git", ["checkout", "-q", "--detach", sha], cd: tmp) do
        File.rm_rf!(copy)
        File.rename!(tmp, copy)
      end
    end
  end

  defp fetched(tmp, sha) do
    if Git.commit(tmp, sha),
      do: :ok,
      else: cmd("git", ["fetch", "-q", "origin", sha], cd: tmp)
  end

  defp seeded(from, build) do
    if File.dir?(build) or not File.dir?(from),
      do: :ok,
      else: seed(from, build)
  end

  defp seed(from, build) do
    case Gatehouse.Clone.copy(from, build) do
      {_, 0} -> PrivateBuild.repoint(from, build)
      {out, status} -> {:error, "cp exited #{status}: " <> out}
    end
  end

  defp intact(build, deps) do
    case PrivateBuild.relink(build, deps) do
      [] ->
        :ok

      links ->
        {:error, "build root #{build} holds dangling links: " <> Enum.join(links, ", ")}
    end
  end

  defp dropin(root, env, opts),
    do:
      Path.join([
        home(env),
        ".config/systemd/user",
        unit(root, opts) <> ".service.d",
        "60-#{slug(root)}-runtime.conf"
      ])

  defp home(env), do: env["HOME"] || System.user_home!()

  # coding-loop/FR-10317: the drop-in of the unit the watch runs in, kept only once the unit reads it back.
  defp pointed(root, env, run_env, opts) do
    file = dropin(root, env, opts)
    keys = Enum.map(run_env, fn {k, _} -> ~s|Environment="#{k}=| end)
    before = File.read(file)

    kept =
      case before do
        {:ok, text} ->
          text |> String.split("\n", trim: true) |> Enum.reject(&String.starts_with?(&1, keys))

        _ ->
          ["[Service]"]
      end

    lines = kept ++ Enum.map(run_env, fn {k, v} -> ~s|Environment="#{k}=#{v}"| end)
    cmd_env = [env: [{"HOME", home(env)}]]

    with {:ok, systemctl} <- systemctl(opts[:path] || env["PATH"] || "") do
      File.mkdir_p!(Path.dirname(file))
      File.write!(file, Enum.join(lines, "\n") <> "\n")

      with :ok <- cmd(systemctl, ["--user", "daemon-reload"], cmd_env),
           :ok <- effective(systemctl, unit(root, opts), run_env, cmd_env) do
        :ok
      else
        error ->
          case before do
            {:ok, text} -> File.write!(file, text)
            _ -> File.rm(file)
          end

          _ = cmd(systemctl, ["--user", "daemon-reload"], cmd_env)
          error
      end
    end
  end

  defp effective(systemctl, unit, run_env, cmd_env) do
    args = ["--user", "show", "-p", "Environment", "--value", unit <> ".service"]

    case Lagrange.Loop.Spawn.cmd(
           systemctl,
           args,
           [stderr_to_stdout: true, deadline: 30_000] ++ cmd_env
         ) do
      {out, 0} ->
        seen =
          for pair <- String.split(out),
              [k, v] <- [String.split(pair, "=", parts: 2)],
              into: %{},
              do: {k, v}

        wrong = for {k, v} <- run_env, seen[k] != v, do: "#{k}=#{seen[k] || "unset"}"

        if wrong == [],
          do: :ok,
          else:
            {:error,
             "#{unit} reads #{Enum.join(wrong, " ")} after the reload: a later drop-in overrides " <>
               "60-*-runtime.conf; the drop-in is put back"}

      {out, status} ->
        {:error, "systemctl show exited #{status}: #{Pin.tail(out)}"}
    end
  end

  defp systemctl(path) do
    case :os.find_executable(~c"systemctl", String.to_charlist(path)) do
      false -> {:error, "no systemctl on PATH"}
      exe -> {:ok, List.to_string(exe)}
    end
  end

  defp prune(dir, slug, keep) do
    shape = ~r/^#{Regex.escape(slug)}-[0-9a-f]{7,40}(\.build|\.tmp)?$/

    for {:ok, names} <- [File.ls(dir)],
        name <- names,
        Regex.match?(shape, name),
        path = Path.join(dir, name),
        copy = String.replace(path, ~r/\.build$/, ""),
        String.ends_with?(name, ".tmp") or not (copy in keep or held?(copy)),
        do: File.rm_rf!(path)

    :ok
  end

  defp cmd(exe, args, opts) do
    case Lagrange.Loop.Spawn.cmd(exe, args, [stderr_to_stdout: true, deadline: 3_600_000] ++ opts) do
      {_, 0} ->
        :ok

      {out, status} ->
        {:error, "#{Path.basename(exe)} #{hd(args)} exited #{status}: #{Pin.tail(out)}"}
    end
  rescue
    e in ErlangError -> {:error, Exception.message(e)}
  end

  @doc """
  One watch pass at `root`'s base `base`: records the running commit, the
  base's pin and the settings' hash when they changed, and keeps the
  `runtime-lag` item while the running commit and the pin are apart for over
  30 minutes, unless the host row declares the running one (`declared?/2`).
  Options: `:now`, `:runtime` (those of `declared?/2`) and those of `Pin.running/2`.
  """
  @spec tick(Path.t(), String.t(), keyword()) :: :ok
  def tick(root, base, opts) do
    config = config(root)

    state = %{
      "running" => Pin.running(root, opts),
      "pinned" => Pin.of(text(Git.run(root, ["show", base <> ":mix.lock"]))),
      "settings" => config |> :erlang.phash2() |> Integer.to_string()
    }

    last =
      case last(root) do
        %{data: ^state} = last -> last
        _ -> Ash.create!(Event, %{repo_root: root, kind: "runtime", data: state}, action: :record)
      end

    now = opts[:now] || DateTime.utc_now()
    declared? = declared?(root, opts[:runtime] || [])
    wanted = if apart?(last, now) and not declared?, do: [item(root, last, now)], else: []
    for item <- Inbox.sync(root, @key, wanted), do: Inbox.announce(root, config, item)
    :ok
  end

  @doc "The newest `runtime` event of `root`, or nil."
  @spec last(Path.t()) :: struct() | nil
  def last(root) do
    Event
    |> Ash.Query.for_read(:last_of_kind, %{repo_root: root, kind: "runtime"})
    |> Ash.read_one!()
  end

  defp apart?(%{data: d} = last, now),
    do:
      d["pinned"] != nil and d["running"] != d["pinned"] and
        DateTime.diff(now, last.inserted_at) > @lag_s

  defp item(root, last, now) do
    %{
      kind: "runtime_lag",
      addressee: "orchestrator",
      key: @key,
      reason:
        line(last) <>
          " (#{div(DateTime.diff(now, last.inserted_at), 60)} min); the watch switches at its next pin move or restart",
      evidence: "mix lagrange.loop status of #{root}, its platform line",
      data: Map.take(last.data, ["running", "pinned"])
    }
  end

  @doc "The platform line of `status` and the brief: the commit the watch runs beside the pin."
  @spec line(struct() | nil) :: String.t()
  def line(nil), do: "platform: no runtime recorded"

  def line(%{data: d} = last) do
    head = "platform: runs #{short(d["running"])}, pins #{short(d["pinned"])}"

    if d["running"] == d["pinned"],
      do: head,
      else:
        head <>
          ", apart since #{DateTime.to_iso8601(DateTime.truncate(last.inserted_at, :second))}"
  end

  defp short(nil), do: "none"
  defp short(sha), do: String.slice(sha, 0, 10)

  defp unit(root, opts),
    do: opts[:unit] || ServiceUnit.own() || ServiceUnit.name(%HostProfile{checkout: root})

  defp slug(root),
    do:
      String.replace_prefix(ServiceUnit.name(%HostProfile{checkout: root}), "lagrange-loop-", "")

  defp text({:ok, text}), do: text
  defp text(_), do: nil

  defp config(root) do
    Config.load(root)
  rescue
    ArgumentError -> nil
  end
end
