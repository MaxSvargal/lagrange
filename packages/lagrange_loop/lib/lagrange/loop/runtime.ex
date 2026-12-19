defmodule Lagrange.Loop.Runtime do
  @moduledoc """
  The Lagrange code the watch runs (`coding-loop/FR-10244`, `coding-loop/FR-10245`,
  `coding-loop/FR-10246`). A watch whose unit runs a runtime copy
  (`LAGRANGE_PATH`) moves, when its checkout's `mix.lock` pins other Lagrange
  code, to a copy of the pinned commit beside it with its own build root
  seeded from the running one by reflink, compiles it, points its unit's
  drop-in at both and keeps no copies but the new and the running one. Each
  tick records one `runtime` event when the running commit, the base's pin or
  the loop's settings change; while the running commit and the pin stay apart
  over 30 minutes one `runtime-lag` item asks the orchestrator.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Config, Git, HostProfile, Inbox, Pin, ServiceUnit}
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
  Moves the unit of the watch in `root` to a runtime copy of the commit
  `root`'s `mix.lock` pins: `:ok` or `{:error, output}`. Options: `:env`
  (default the system's), `:elixir_lib` (the toolchain, `ServiceUnit.mix/1`)
  and `:path` (where `systemctl` is found, default `PATH`).
  """
  @spec switch(Path.t(), keyword()) :: :ok | {:error, String.t()}
  def switch(root, opts \\ []) do
    env = opts[:env] || Lagrange.Env.all()
    running = env["LAGRANGE_PATH"]
    slug = slug(root)

    with {url, sha} <-
           Pin.git(text(File.read(Path.join(root, "mix.lock"))), "lagrange") ||
             {:error, "mix.lock pins no git lagrange"},
         copy = Path.join(Path.dirname(running), "#{slug}-#{String.slice(sha, 0, 10)}"),
         build = copy <> ".build",
         :ok <- copied(copy, url, sha),
         :ok <- seeded(env["MIX_BUILD_ROOT"] || Path.join(root, "_build"), build),
         {:ok, mix} <- ServiceUnit.mix(opts[:elixir_lib] || to_string(:code.lib_dir(:elixir))),
         run_env = [{"LAGRANGE_PATH", copy}, {"MIX_BUILD_ROOT", build}],
         :ok <- cmd(mix, ["deps.get"], cd: root, env: run_env),
         :ok <- cmd(mix, ["compile"], cd: root, env: run_env),
         :ok <- dropin(root, env, run_env),
         :ok <- reload(opts[:path] || env["PATH"] || "") do
      prune(Path.dirname(copy), slug, [copy, running])
    end
  end

  defp copied(copy, url, sha) do
    tmp = copy <> ".tmp"

    if commit(copy) == sha do
      :ok
    else
      File.rm_rf!(tmp)
      File.mkdir_p!(tmp)

      with :ok <- cmd("git", ["init", "-q"], cd: tmp),
           :ok <- cmd("git", ["fetch", "-q", "--depth", "1", "--no-tags", url, sha], cd: tmp),
           :ok <- cmd("git", ["checkout", "-q", "--detach", sha], cd: tmp) do
        File.rm_rf!(copy)
        File.rename!(tmp, copy)
      end
    end
  end

  defp seeded(from, build) do
    if File.dir?(build) or not File.dir?(from),
      do: :ok,
      else: cmd("cp", ["-a", "--reflink=auto", from, build], [])
  end

  defp dropin(root, env, run_env) do
    slug = slug(root)
    home = env["HOME"] || System.user_home!()

    file =
      Path.join([home, ".config/systemd/user", unit(root) <> ".d", "60-#{slug}-runtime.conf"])

    keys = Enum.map(run_env, fn {k, _} -> ~s|Environment="#{k}=| end)

    kept =
      case File.read(file) do
        {:ok, text} ->
          text |> String.split("\n", trim: true) |> Enum.reject(&String.starts_with?(&1, keys))

        _ ->
          ["[Service]"]
      end

    File.mkdir_p!(Path.dirname(file))

    lines = kept ++ Enum.map(run_env, fn {k, v} -> ~s|Environment="#{k}=#{v}"| end)
    File.write!(file, Enum.join(lines, "\n") <> "\n")
  end

  defp reload(path) do
    case :os.find_executable(~c"systemctl", String.to_charlist(path)) do
      false -> {:error, "no systemctl on PATH"}
      exe -> cmd(List.to_string(exe), ["--user", "daemon-reload"], [])
    end
  end

  defp prune(dir, slug, keep) do
    shape = ~r/^#{Regex.escape(slug)}-[0-9a-f]{7,40}(\.build|\.tmp)?$/

    for name <- File.ls!(dir),
        Regex.match?(shape, name),
        path = Path.join(dir, name),
        String.replace(path, ~r/\.(build|tmp)$/, "") not in keep,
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
  30 minutes. Options: `:now` and those of `Pin.running/2`.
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
    wanted = if apart?(last, now), do: [item(root, last, now)], else: []
    for item <- Inbox.sync(root, @key, wanted), do: Inbox.announce(root, config, item)
    :ok
  end

  @doc "The newest `runtime` event of `root`, or nil."
  @spec last(Path.t()) :: struct() | nil
  def last(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == "runtime")
    |> Ash.Query.sort(inserted_at: :desc, seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
  end

  defp apart?(%{data: d} = last, now),
    do: d["running"] != d["pinned"] and DateTime.diff(now, last.inserted_at) > @lag_s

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

  defp unit(root), do: ServiceUnit.name(%HostProfile{checkout: root}) <> ".service"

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
