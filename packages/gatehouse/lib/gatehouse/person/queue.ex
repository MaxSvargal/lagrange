defmodule Gatehouse.Person.Queue do
  @moduledoc """
  The person-step queue (`coding-loop/FR-686`, `coding-loop/FR-687`): a
  directory a person reads with `ls`, at `LAGRANGE_PERSON_QUEUE`, else
  `~/.local/state/lagrange/person-queue`.

      pending/NAME                 added, waiting for approval
      approved/SEQ-NAME            approved, with approved/SEQ-NAME.approved
      done/SEQ-NAME/               runbook, approved, state, exit, output.log, started, ended
      refused/SEQ-NAME/            runbook, reason

  SEQ is six digits, one more than the highest in `approved/`, `done/` and
  `refused/`. The marker holds `sha256: HEX`, `by: ACTOR` and `at: ISO8601`.
  Approval refuses the actors `agent` and `runner` (design D6, with its
  limit: one account, so the marker stops an edit after approval and an
  agent that uses the command, not a hostile process).

  `run/1` is the one runner (design D7): a loopback port is its lock, each
  approved item moves to `done/` before it runs, so it runs once, and an
  item a crash left `running` is marked `lost` and never runs again. A
  runbook's `in DIR` should be absolute here, as the runbook runs from
  `done/SEQ-NAME/`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Actor, Config, Seat, Worktrees}
  alias Gatehouse.Person.Runbook

  @dirs ~w(pending approved done refused)
  @port 47_615
  @label "dev.lagrange.person-queue"

  @doc "The queue's root directory."
  @spec root() :: Path.t()
  def root do
    case Config.env("LAGRANGE_PERSON_QUEUE") do
      dir when is_binary(dir) and dir != "" -> Path.expand(dir)
      _ -> Path.join(System.user_home!(), ".local/state/lagrange/person-queue")
    end
  end

  @doc "The directory `name` (#{Enum.join(@dirs, ", ")}) under the root."
  @spec dir(String.t()) :: Path.t()
  def dir(name) when name in @dirs, do: Path.join(root(), name)

  @doc "Copies the runbook at `path` into `pending/` under its file name."
  @spec add(Path.t()) :: {:ok, Path.t()} | {:error, String.t()}
  def add(path) do
    name = Path.basename(path)
    target = Path.join(dir("pending"), name)

    cond do
      not File.regular?(path) ->
        {:error, "#{path} is not a file"}

      not name?(name) ->
        {:error, "#{name}: a name is letters, digits, `_`, `.` and `-`"}

      File.exists?(target) ->
        {:error, "#{target} is already pending"}

      true ->
        File.mkdir_p!(dir("pending"))
        File.cp!(path, target)
        {:ok, target}
    end
  end

  @doc """
  Approves the pending runbook `name` as the actor `GATEHOUSE_ACTOR` names:
  writes its marker, then moves it into `approved/` under the next SEQ.
  """
  @spec approve(String.t()) :: {:ok, Path.t()} | {:error, String.t()}
  def approve(name) do
    raw = Config.env("GATEHOUSE_ACTOR")
    pending = Path.join(dir("pending"), name)

    cond do
      Actor.parse(raw) in [:agent, :runner] ->
        {:error, "an #{raw} may not approve a person step; #{name} stays pending"}

      not name?(name) or not File.regular?(pending) ->
        {:error, "no pending runbook #{name} in #{dir("pending")}"}

      true ->
        File.mkdir_p!(dir("approved"))
        item = Path.join(dir("approved"), seq(next_seq()) <> "-" <> name)

        File.write!(item <> ".approved", """
        sha256: #{digest(pending)}
        by: #{if raw in [nil, ""], do: "person", else: raw}
        at: #{DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()}
        """)

        case File.rename(pending, item) do
          :ok ->
            {:ok, item}

          {:error, reason} ->
            File.rm(item <> ".approved")
            {:error, "#{pending}: #{:file.format_error(reason)}"}
        end
    end
  end

  @doc "The lock port: `LAGRANGE_PERSON_QUEUE_PORT`, else #{@port}."
  @spec port() :: :inet.port_number()
  def port do
    case Integer.parse(Config.env("LAGRANGE_PERSON_QUEUE_PORT") || "") do
      {n, ""} when n in 1..65_535 -> n
      _ -> @port
    end
  end

  @doc """
  Runs every approved item once, in SEQ order, reporting each line through
  `report`. `:busy` when another runner holds the lock; else the items it
  handled, as `{name, state}`.
  """
  @spec run((String.t() -> any())) :: :busy | {:ran, [{String.t(), String.t()}]}
  def run(report) do
    case :gen_tcp.listen(port(), [:binary, ip: {127, 0, 0, 1}, active: false, reuseaddr: false]) do
      {:ok, lock} ->
        try do
          lost(report)
          {:ran, drain(report, [])}
        after
          :gen_tcp.close(lock)
        end

      {:error, _held} ->
        report.("person queue: another runner holds it")
        :busy
    end
  end

  # An item left `running` by a crash: it may have done some steps, so it
  # never runs again.
  defp lost(report) do
    for name <- entries("done"),
        state = Path.join([dir("done"), name, "state"]),
        read(state) == "running" do
      File.write!(state, "lost\n")
      report.("person queue: #{name} was left running; marked lost, not run again")
    end
  end

  defp drain(report, handled) do
    case entries("approved") do
      [] -> Enum.reverse(handled)
      [name | _] -> drain(report, [{name, item(name, report)} | handled])
    end
  end

  defp item(name, report) do
    file = Path.join(dir("approved"), name)

    case approval(file) do
      :ok -> execute(name, file, report)
      {:refused, reason} -> refuse(name, file, reason, report)
    end
  end

  defp approval(file) do
    marker = file <> ".approved"

    with {:ok, text} <- File.read(marker),
         [_, sha] <- Regex.run(~r/^sha256: ([0-9a-f]{64})$/m, text) do
      actual = digest(file)

      if actual == sha,
        do: :ok,
        else: {:refused, "changed after approval: sha256 #{actual}, approved #{sha}"}
    else
      {:error, _} -> {:refused, "no approval marker"}
      nil -> {:refused, "the approval marker holds no sha256"}
    end
  end

  defp refuse(name, file, reason, report) do
    item = Path.join(dir("refused"), name)
    File.mkdir_p!(item)
    File.rename!(file, Path.join(item, "runbook"))

    if File.exists?(file <> ".approved"),
      do: File.rename!(file <> ".approved", Path.join(item, "approved"))

    File.write!(Path.join(item, "reason"), reason <> "\n")
    report.("person queue: refused #{name}: #{reason}")
    "refused"
  end

  # Moved to `done/` first: a second runner, or this one after a crash,
  # never finds it approved again.
  defp execute(name, file, report) do
    item = Path.join(dir("done"), name)

    if File.exists?(item) do
      refuse(name, file, "#{item} already exists", report)
    else
      File.mkdir_p!(item)
      runbook = Path.join(item, "runbook")
      File.rename!(file, runbook)
      File.rename!(file <> ".approved", Path.join(item, "approved"))
      File.write!(Path.join(item, "state"), "running\n")
      File.write!(Path.join(item, "started"), now() <> "\n")
      out = Path.join(item, "output.log")
      File.write!(out, "")
      report.("person queue: running #{name}")
      say = fn line -> File.write!(out, line <> "\n", [:append]) end

      result =
        try do
          Runbook.run(runbook, say,
            into: File.stream!(out, [:append]),
            actor: :person,
            env: [{"GATEHOUSE_ACTOR", nil}],
            log: Path.join(item, "steps.log")
          )
        rescue
          error -> {:error, Exception.message(error)}
        end

      {state, exit} =
        case result do
          {:ok, _} ->
            {"ok", 0}

          {:stopped, _, _, _, status} ->
            {"failed", status}

          {:error, reason} ->
            say.("cannot run: " <> reason)
            {"failed", 2}
        end

      File.write!(Path.join(item, "exit"), "#{exit}\n")
      File.write!(Path.join(item, "ended"), now() <> "\n")
      File.write!(Path.join(item, "state"), state <> "\n")
      report.("person queue: #{name} #{state}, exit #{exit}")
      state
    end
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  @doc "The runner's LaunchAgent plist file (design D8)."
  @spec plist_path() :: Path.t()
  def plist_path,
    do: Path.join([Seat.Prune.home(), "Library", "LaunchAgents", @label <> ".plist"])

  @doc """
  Writes and loads the runner's LaunchAgent for the main checkout of
  `root`, or with `print: true` only returns its plist. The agent runs
  `mix gatehouse.person queue run` when `approved/` changes and every
  minute; the home, `mix` and `launchctl` come from `Gatehouse.Seat.Prune`.
  """
  @spec install(Path.t(), keyword()) :: {:ok, [String.t()]} | {:error, String.t()}
  def install(root, opts \\ []) do
    case Seat.Prune.mix() do
      nil ->
        {:error, "no `mix` on PATH; the agent runs the `mix` of the PATH it is given"}

      mix ->
        body = plist(mix, Worktrees.main(root))

        if Keyword.get(opts, :print, false) do
          {:ok, [body]}
        else
          File.mkdir_p!(dir("approved"))
          changed? = File.read(plist_path()) != {:ok, body}

          if changed? do
            File.mkdir_p!(Path.dirname(plist_path()))
            File.write!(plist_path(), body)
          end

          case Seat.Prune.load(@label, plist_path(), changed?) do
            {:failed, message} ->
              {:error, "wrote #{plist_path()}, but launchctl could not load it: #{message}"}

            :unchanged ->
              {:ok, ["already installed: #{@label}"]}

            :loaded ->
              {:ok, ["installed #{@label}: runs approved items of #{root()}, log #{log_path()}"]}
          end
        end
    end
  end

  defp log_path, do: Path.join(root(), "runner.log")

  @doc false
  @spec plist(Path.t(), Path.t()) :: String.t()
  def plist(mix, checkout) do
    path = Config.env("PATH") || "/usr/local/bin:/usr/bin:/bin"

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>Label</key><string>#{@label}</string>
      <key>ProgramArguments</key>
      <array>
        <string>#{Seat.Prune.xml(mix)}</string>
        <string>gatehouse.person</string>
        <string>queue</string>
        <string>run</string>
      </array>
      <key>WorkingDirectory</key><string>#{Seat.Prune.xml(checkout)}</string>
      <key>EnvironmentVariables</key>
      <dict>
        <key>PATH</key><string>#{Seat.Prune.xml(path)}</string>
        <key>HOME</key><string>#{Seat.Prune.xml(Seat.Prune.home())}</string>
        <key>LAGRANGE_PERSON_QUEUE</key><string>#{Seat.Prune.xml(root())}</string>
        <key>LAGRANGE_PERSON_QUEUE_PORT</key><string>#{port()}</string>
      </dict>
      <key>WatchPaths</key>
      <array>
        <string>#{Seat.Prune.xml(dir("approved"))}</string>
      </array>
      <key>StartInterval</key><integer>60</integer>
      <key>StandardOutPath</key><string>#{Seat.Prune.xml(log_path())}</string>
      <key>StandardErrorPath</key><string>#{Seat.Prune.xml(log_path())}</string>
      <key>ProcessType</key><string>Background</string>
    </dict>
    </plist>
    """
  end

  @doc "Each item as `{dir, name, state}`, in directory then name order."
  @spec status() :: [{String.t(), String.t(), String.t()}]
  def status do
    for d <- @dirs, name <- entries(d) do
      {d, name, state(d, name)}
    end
  end

  defp state("pending", _name), do: "pending"

  defp state("approved", name) do
    if File.exists?(Path.join(dir("approved"), name <> ".approved")),
      do: "approved",
      else: "unapproved"
  end

  defp state("done", name) do
    item = Path.join(dir("done"), name)
    state = read(Path.join(item, "state")) || "unknown"

    case read(Path.join(item, "exit")) do
      nil -> state
      exit -> "#{state}, exit #{exit}"
    end
  end

  defp state("refused", name),
    do: "refused: " <> (read(Path.join([dir("refused"), name, "reason"])) || "no reason")

  @doc false
  @spec entries(String.t()) :: [String.t()]
  def entries(d) do
    case File.ls(dir(d)) do
      {:ok, names} -> names |> Enum.reject(&String.ends_with?(&1, ".approved")) |> Enum.sort()
      _ -> []
    end
  end

  @doc "The sha256 of the file at `path`, lowercase hex."
  @spec digest(Path.t()) :: String.t()
  def digest(path), do: :crypto.hash(:sha256, File.read!(path)) |> Base.encode16(case: :lower)

  @doc false
  @spec read(Path.t()) :: String.t() | nil
  def read(path) do
    case File.read(path) do
      {:ok, text} -> String.trim(text)
      _ -> nil
    end
  end

  defp next_seq do
    ~w(approved done refused)
    |> Enum.flat_map(&entries/1)
    |> Enum.flat_map(fn name ->
      case Integer.parse(name) do
        {n, "-" <> _} -> [n]
        _ -> []
      end
    end)
    |> Enum.max(fn -> 0 end)
    |> Kernel.+(1)
  end

  defp seq(n), do: n |> Integer.to_string() |> String.pad_leading(6, "0")

  defp name?(name), do: name =~ ~r/\A[A-Za-z0-9_][A-Za-z0-9_.-]*\z/
end
