defmodule Gatehouse.Seat.Prune do
  @moduledoc """
  The seat's daily prune of finished lane worktrees (`testing/FR-1342`): the
  registry of repositories (`~/.config/lagrange/seat-repos`, one absolute
  path per line), the macOS LaunchAgent `dev.lagrange.seat.prune` that runs
  `mix gatehouse.seat.prune`, and the run itself, which sweeps aborted-fetch
  garbage in each registered repository (`testing/FR-2074`) and runs
  `mix gatehouse.lanes.prune` in those with linked worktrees, printing as it
  goes. The repositories share one time budget (`testing/FR-12283`): each
  gets what is left divided by those still to run.

  The home directory, the operating system, the `launchctl` runner and the
  per-repository runner come from `Gatehouse.Config.override(:seat)` (a
  keyword list) when set, for a test; otherwise from the machine.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Config, Worktrees}

  @label "dev.lagrange.seat.prune"
  @hour 4
  @minute 15
  # Under the hour the seat's systemd unit allows.
  @budget_seconds 2700

  @doc "The LaunchAgent's label."
  @spec label() :: String.t()
  def label, do: @label

  @doc "The registry file under the seat's home."
  @spec registry() :: Path.t()
  def registry, do: Path.join([home(), ".config", "lagrange", "seat-repos"])

  @doc "The LaunchAgent's plist file."
  @spec plist_path() :: Path.t()
  def plist_path, do: Path.join([home(), "Library", "LaunchAgents", @label <> ".plist"])

  @doc "The log file the agent's output goes to."
  @spec log_path() :: Path.t()
  def log_path, do: Path.join([home(), "Library", "Logs", "lagrange", "seat-prune.log"])

  @doc "The registered repository paths, in file order."
  @spec repos() :: [Path.t()]
  def repos do
    case File.read(registry()) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&String.trim/1)
      {:error, _} -> []
    end
  end

  @doc "Adds `path` to the registry, sorted and without a duplicate: `:added` or `:present`."
  @spec register(Path.t()) :: :added | :present
  def register(path) do
    current = repos()

    if path in current do
      :present
    else
      File.mkdir_p!(Path.dirname(registry()))
      File.write!(registry(), Enum.join(Enum.sort([path | current]), "\n") <> "\n")
      :added
    end
  end

  @doc """
  Registers the repository of `root` and, on macOS, writes and loads the
  agent. Returns the lines to print. Option `:load` (default `true`) false
  writes the plist and does not call `launchctl`.
  """
  @spec install(Path.t(), keyword()) :: {:ok, [String.t()]} | {:error, String.t()}
  def install(root, opts \\ []) do
    main = Worktrees.main(root)
    registered = register(main)

    case os() do
      :macos -> agent(main, registered, Keyword.get(opts, :load, true))
      _ -> {:ok, [registered_line(registered, main), not_macos()]}
    end
  end

  defp agent(main, registered, load?) do
    case mix() do
      nil ->
        {:error, "no `mix` on PATH; the agent runs the `mix` of the PATH it is given"}

      mix ->
        body = plist(mix, main)
        changed? = File.read(plist_path()) != {:ok, body}

        if changed? do
          File.mkdir_p!(Path.dirname(plist_path()))
          File.mkdir_p!(Path.dirname(log_path()))
          File.write!(plist_path(), body)
        end

        loaded = if load?, do: load(@label, plist_path(), changed?), else: :skipped
        lines(registered, main, changed?, loaded)
    end
  end

  @doc """
  Loads the LaunchAgent `label` from `plist`, booting out a loaded one first
  when `changed?`: `:loaded`, `:unchanged` or `{:failed, message}`.
  """
  @spec load(String.t(), Path.t(), boolean()) :: :loaded | :unchanged | {:failed, String.t()}
  def load(label, plist, changed?) do
    target = "gui/#{uid()}"
    loaded? = match?({_, 0}, launchctl(["print", "#{target}/#{label}"]))

    cond do
      loaded? and not changed? ->
        :unchanged

      true ->
        if loaded?, do: launchctl(["bootout", "#{target}/#{label}"])

        case launchctl(["bootstrap", target, plist]) do
          {_, 0} -> :loaded
          {out, _} -> {:failed, String.trim(out)}
        end
    end
  end

  defp lines(registered, main, changed?, loaded) do
    head = registered_line(registered, main)

    case loaded do
      {:failed, message} ->
        {:ok,
         [
           head,
           "wrote #{plist_path()}, but launchctl could not load it: #{message}",
           "landing and `lane.new` still prune; load it from a login session with " <>
             "`launchctl bootstrap gui/#{uid()} #{plist_path()}`"
         ]}

      _ ->
        state =
          cond do
            changed? or loaded == :loaded ->
              "installed #{@label} (daily at #{pad(@hour)}:#{pad(@minute)}, log #{log_path()})"

            true ->
              "already installed: #{@label}"
          end

        extra = if loaded == :skipped, do: ["not loaded (--no-load)"], else: []
        {:ok, [head, state | extra]}
    end
  end

  defp registered_line(:added, main), do: "registered #{main}"
  defp registered_line(:present, main), do: "#{main} already registered"

  defp not_macos,
    do: "no scheduler installed here; a landing and `mix gatehouse.lane.new` prune on this seat"

  @doc "The plist text of the agent that runs `mix gatehouse.seat.prune` in `checkout`."
  @spec plist(Path.t(), Path.t()) :: String.t()
  def plist(mix, checkout) do
    path = System.get_env("PATH") || "/usr/local/bin:/usr/bin:/bin"

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>Label</key><string>#{@label}</string>
      <key>ProgramArguments</key>
      <array>
        <string>#{xml(mix)}</string>
        <string>gatehouse.seat.prune</string>
      </array>
      <key>WorkingDirectory</key><string>#{xml(checkout)}</string>
      <key>EnvironmentVariables</key>
      <dict>
        <key>PATH</key><string>#{xml(path)}</string>
        <key>HOME</key><string>#{xml(home())}</string>
      </dict>
      <key>StartCalendarInterval</key>
      <dict>
        <key>Hour</key><integer>#{@hour}</integer>
        <key>Minute</key><integer>#{@minute}</integer>
      </dict>
      <key>StandardOutPath</key><string>#{xml(log_path())}</string>
      <key>StandardErrorPath</key><string>#{xml(log_path())}</string>
      <key>ProcessType</key><string>Background</string>
      <key>Nice</key><integer>10</integer>
    </dict>
    </plist>
    """
  end

  @doc false
  @spec xml(String.t()) :: String.t()
  def xml(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end

  defp pad(n), do: n |> Integer.to_string() |> String.pad_leading(2, "0")

  @doc """
  Runs the prune in every registered repository, printing one line per
  event through `report`: the sweep of aborted-fetch garbage and `git gc
  --auto` (`testing/FR-2074`), then the lane prune where the repository has
  linked worktrees. A path that is not a repository is skipped, a failing
  repository does not stop the next. The runner is `fn path, env ->
  {unprinted output, exit code}`. Always returns `:ok`.
  """
  @spec prune_all((String.t() -> any())) :: :ok
  def prune_all(report) do
    runner = setting(:runner) || (&run_prune/2)
    report.("seat prune at #{DateTime.utc_now() |> DateTime.to_iso8601()}")
    bound = garbage_hours()
    repos = repos()
    deadline = System.monotonic_time(:second) + budget_seconds()

    Enum.reduce(repos, Enum.count(repos, &lanes?/1), fn path, waiting ->
      if repository?(path) do
        report.("== #{path}")
        share = max(div(deadline - System.monotonic_time(:second), max(waiting, 1)), 1)
        lanes? = lanes?(path)

        try do
          report.(sweep(path, bound))
          if lanes?, do: lanes(runner, path, share, report)
        rescue
          error -> report.("#{path}: #{Exception.message(error)}")
        end

        if lanes?, do: waiting - 1, else: waiting
      else
        report.("skip #{path}: not a repository")
        waiting
      end
    end)

    :ok
  end

  defp budget_seconds do
    case Integer.parse(Config.env("GATEHOUSE_PRUNE_BUDGET_SECONDS") || "") do
      {seconds, ""} when seconds > 0 -> seconds
      _ -> @budget_seconds
    end
  end

  defp lanes?(path), do: repository?(path) and worktrees?(path)

  defp lanes(runner, path, share, report) do
    {out, code} = runner.(path, [{"GATEHOUSE_PRUNE_BUDGET_SECONDS", to_string(share)}])
    out = String.trim_trailing(out)
    if code != 0, do: report.("#{path}: exit #{code}")
    if out != "", do: report.(out)
  end

  defp garbage_hours do
    case Config.env("GATEHOUSE_SEAT_GARBAGE_HOURS") do
      nil ->
        {:ok, 6}

      value ->
        case Integer.parse(value) do
          {hours, ""} when hours > 0 -> {:ok, hours}
          _ -> {:error, value}
        end
    end
  end

  defp sweep(path, {:error, value}),
    do:
      "garbage: kept in #{path}; GATEHOUSE_SEAT_GARBAGE_HOURS=#{value} is not a positive integer"

  defp sweep(path, {:ok, hours}) do
    {dir, 0} =
      System.cmd("git", ["-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"],
        stderr_to_stdout: true
      )

    objects = Path.join(String.trim(dir), "objects")
    before = System.os_time(:second) - hours * 3600

    removed =
      for pattern <- ["pack/tmp_pack_*", "pack/tmp_idx_*", "tmp_obj_*"],
          file <- Path.wildcard(Path.join(objects, pattern)),
          {:ok, %{mtime: mtime, size: size}} <- [File.stat(file, time: :posix)],
          mtime < before,
          File.rm(file) == :ok,
          do: size

    gc =
      case System.cmd("git", ["-C", path, "-c", "gc.autoDetach=false", "gc", "--auto", "--quiet"],
             stderr_to_stdout: true
           ) do
        {_, 0} -> ""
        {out, code} -> "; git gc --auto exit #{code}: #{String.trim(out)}"
      end

    "garbage: removed #{length(removed)} files, #{Enum.sum(removed)} bytes in #{path}" <> gc
  end

  defp repository?(path),
    do: File.dir?(path) and File.exists?(Path.join(path, ".git"))

  defp worktrees?(path) do
    git = Path.join(path, ".git")
    not File.dir?(git) or match?({:ok, [_ | _]}, File.ls(Path.join(git, "worktrees")))
  end

  defp run_prune(path, env) do
    case mix() do
      nil ->
        {"no `mix` on PATH", 127}

      mix ->
        opts = [cd: path, env: env, stderr_to_stdout: true, into: IO.stream()]
        {_stream, code} = System.cmd(mix, ["gatehouse.lanes.prune"], opts)
        {"", code}
    end
  end

  @doc false
  @spec mix() :: Path.t() | nil
  def mix, do: setting(:mix) || System.find_executable("mix")

  @doc false
  @spec home() :: Path.t()
  def home, do: setting(:home) || System.user_home!()

  defp os do
    case setting(:os) do
      nil -> if match?({:unix, :darwin}, :os.type()), do: :macos, else: :other
      os -> os
    end
  end

  defp uid do
    case setting(:uid) do
      nil -> "id" |> System.cmd(["-u"]) |> elem(0) |> String.trim()
      uid -> to_string(uid)
    end
  end

  defp launchctl(args) do
    case setting(:launchctl) do
      nil -> System.cmd("launchctl", args, stderr_to_stdout: true)
      fun -> fun.(args)
    end
  end

  defp setting(key), do: Keyword.get(Config.override(:seat) || [], key)
end
