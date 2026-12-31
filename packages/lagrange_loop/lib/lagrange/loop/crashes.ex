defmodule Lagrange.Loop.Crashes do
  @moduledoc """
  The class of a loop's crash (`coding-loop/FR-324`): `platform` when the
  platform's own code or the host ended the run, `change` otherwise. A
  full disk is the host's: an `:enospc` reason, a `File.Error` holding it,
  or a message saying "no space left on device" in any case is `platform`,
  and so is a `{:shutdown, 75}` exit, the host too busy to run a gate, and
  an error of the loop database (`Postgrex.Error`, `DBConnection`), a git
  call in a working tree that is gone (`coding-loop/FR-12301`), a file the
  runner may not touch, a git call past its time and a unit that did not start
  (`coding-loop/FR-12496`).
  A platform crash is started again on changed code or after a backoff, at
  most `@limit` times (`coding-loop/FR-325`), and past the limit the watch
  asks a person once (`coding-loop/FR-326`). `identity/0` is the code
  identity the crash records and the watch compares.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Build, Inbox}
  alias Lagrange.Loop.Store.{Event, Loop, LoopMove}

  @limit 3
  @first 10 * 60
  @cap 60 * 60
  @platform [UndefinedFunctionError, FunctionClauseError, KeyError, BadFunctionError]
  @apps [:lagrange_loop, :gatehouse, :gatehouse_openspec]

  @doc """
  The class of a run that ended with `kind` and `reason` (as `catch kind,
  reason` reads them) and `stacktrace`: `"platform"` or `"change"`.
  """
  @spec class(:error | :exit | :throw, term(), Exception.stacktrace()) :: String.t()
  def class(:error, %{__struct__: struct}, [{module, _fun, _args, _loc} | _])
      when struct in @platform,
      do: if(platform_module?(module), do: "platform", else: "change")

  def class(:exit, reason, _stacktrace) when reason == :killed, do: "platform"
  def class(:exit, {:killed, _}, _stacktrace), do: "platform"
  def class(:exit, {:shutdown, 75}, _stacktrace), do: "platform"

  def class(kind, reason, _stacktrace) when kind in [:error, :exit],
    do: if(host?(reason), do: "platform", else: "change")

  def class(_kind, _reason, _stacktrace), do: "change"

  @host [
    ~r/no space left on device/i,
    ~r/module (Lagrange|Gatehouse)\.[\w.]+ is not available/,
    ~r/function (Lagrange|Gatehouse)\.[\w.]+\/\d+ is undefined/,
    ~r/query_canceled|canceling statement due to statement timeout/,
    ~r/\(Postgrex\.Error\)|DBConnection\.ConnectionError/,
    ~r/idle cores of \d+, below the floor/,
    ~r/fatal: (not a git repository|cannot change to )/,
    ~r/\Acould not .+: permission denied|\(File\.Error\) could not .+: permission denied/,
    ~r/git \S.* timed out after \d+ s|git \w+ timed out/,
    ~r/\Asystemd-run exited \d+/
  ]

  defp host?(:enospc), do: true
  defp host?({:enospc, _}), do: true
  defp host?(%{reason: :enospc}), do: true
  defp host?(text) when is_binary(text), do: Enum.any?(@host, &(text =~ &1))

  defp host?(%File.Error{reason: :enoent, path: path}) when is_binary(path),
    do: not File.dir?(Path.dirname(path))

  defp host?(%{__exception__: true} = exception), do: host?(Exception.message(exception))
  defp host?(_reason), do: false

  @unit_host [
    ~r/Failed with result '(oom-kill|signal)'/,
    ~r/the seat sent no build/,
    ~r/the seat's compile for \S+ exited/,
    ~r/Can't continue due to errors on dependencies/,
    ~r/could not compile dependency/,
    ~r/waited \d+ s for (a seat|room)/,
    ~r/idle cores of \d+, below the floor/,
    ~r/module (Lagrange|Gatehouse)\.[\w.]+ is not available/,
    ~r/no space left on device/i
  ]

  @doc """
  The class of a loop unit that ended with systemd result `result` and the
  journal `tail` (`coding-loop/FR-273`): `platform` when the host killed it
  or its last lines show the build, the gate host or the disk ended it.
  """
  @spec unit_class(String.t() | nil, String.t() | nil) :: String.t() | nil
  def unit_class(result, tail \\ nil)
  def unit_class(result, _tail) when result in ["oom-kill", "signal"], do: "platform"

  def unit_class(_result, tail) when is_binary(tail),
    do: if(Enum.any?(@unit_host, &(tail =~ &1)), do: "platform")

  def unit_class(_result, _tail), do: nil

  # A module of a Lagrange application; a module no application holds is one
  # only when it cannot be loaded and its name is a Lagrange one (code since
  # removed), so a loaded test or script module is never the platform's.
  defp platform_module?(module) do
    case Application.get_application(module) do
      nil ->
        not Code.ensure_loaded?(module) and
          String.starts_with?(inspect(module), ["Lagrange.", "Gatehouse."])

      app ->
        app in @apps or String.starts_with?(Atom.to_string(app), "lagrange")
    end
  end

  @doc """
  The identity of the code this BEAM runs: the SHA-256 of the MD5 of each
  module of the loop's applications, the loaded version where one is
  loaded and the object file otherwise, so two BEAMs on one build agree
  and a BEAM holding old code differs from one on the new build.
  """
  @spec identity() :: String.t()
  def identity do
    @apps
    |> Enum.flat_map(&(Application.spec(&1, :modules) || []))
    |> Enum.sort()
    |> Enum.map(&md5/1)
    |> then(&:crypto.hash(:sha256, :erlang.term_to_binary(&1)))
    |> Base.encode16(case: :lower)
  end

  defp md5(module) do
    if :erlang.module_loaded(module) do
      module.module_info(:md5)
    else
      case :code.which(module) do
        path when is_list(path) ->
          case :beam_lib.md5(path) do
            {:ok, {_, md5}} -> md5
            _ -> nil
          end

        _ ->
          nil
      end
    end
  end

  @doc """
  The loaded modules of the loop's applications whose object file on disk
  differs from the loaded code, sorted (`coding-loop/FR-1916`): `[]` while this
  BEAM runs the installed build.
  """
  @spec stale([module()]) :: [module()]
  def stale(mine \\ Enum.flat_map(@apps, &(Application.spec(&1, :modules) || []))) do
    for({module, :modified} <- :code.module_status(mine), do: module)
    |> Enum.reject(&Build.moved?/1)
    |> Enum.sort()
  end

  @doc """
  The wait after the `n`th platform crash of a change, in seconds: 10
  minutes doubled for each earlier one, at most 60 minutes.
  """
  @spec backoff(pos_integer()) :: pos_integer()
  def backoff(n) when n >= 1, do: min(@first * Integer.pow(2, min(n - 1, 16)), @cap)

  @doc "The `crashed` events of `root` by loop id, the newest for each loop."
  @spec events(Path.t()) :: %{String.t() => struct()}
  def events(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "crashed")
    |> Ash.read!()
    |> Map.new(&{&1.loop_id, &1})
  end

  @doc """
  Ends `failed` each live loop of `root` that recorded a `crashed` event,
  which gives its keys back; the loops it ended.
  """
  @spec settle(Path.t()) :: [struct()]
  def settle(root) do
    case Map.keys(events(root)) do
      [] ->
        []

      ids ->
        Loop
        |> Ash.Query.for_read(:in_repo, %{repo_root: root})
        |> Ash.Query.filter(is_nil(outcome) and id in ^ids)
        |> Ash.read!()
        |> Enum.map(&LoopMove.finish(&1, :failed))
    end
  end

  @doc "Whether the `crashed` event `event` is of class platform, or its error is the host's."
  @spec platform?(struct() | nil) :: boolean()
  def platform?(%{data: %{"class" => "platform"}}), do: true
  def platform?(%{data: %{"error" => error}}) when is_binary(error), do: host?(error)
  def platform?(_event), do: false

  @doc """
  Whether the `orphaned` event `event` names a host cause
  (`coding-loop/FR-570`): a unit of class platform, a lapsed key, or a run
  silent past its turn bound with no agent process left.
  """
  @spec host_orphan?(struct()) :: boolean()
  def host_orphan?(%{data: %{"class" => "platform"}}), do: true
  def host_orphan?(%{data: %{"reason" => "lease lapsed"}}), do: true
  def host_orphan?(%{data: %{"reason" => "no record for " <> _}}), do: true
  def host_orphan?(_event), do: false

  @doc """
  The restart decision for a change whose code loops `loops` (newest
  first, refused ones aside) all ended orphaned or in a platform crash, at
  least one of them a crash (`crashed`, by loop id): `:start`, `{:wait,
  reason, blocker}` or `{:exhausted, count, newest}`. `identity` is the
  code identity the watch reads now, or a function that reads it. The limit
  counts every one of `loops`, so orphanings and platform crashes together
  stay under it (`coding-loop/FR-346`); the backoff doubles per platform
  crash. Past the limit, a newest platform crash recorded under other code
  than `identity`, or none named, starts once more; a crash on that code keeps the limit
  (`coding-loop/FR-2260`).
  """
  @spec decide([struct()], map(), String.t() | (-> String.t()), DateTime.t()) ::
          :start | {:wait, String.t(), String.t()} | {:exhausted, pos_integer(), struct()}
  def decide([newest | _] = loops, crashed, identity, now) do
    n = Enum.count(loops, &platform?(crashed[&1.id]))
    event = crashed[newest.id]

    cond do
      length(loops) >= @limit and platform?(event) and event.data["identity"] != read(identity) ->
        :start

      length(loops) >= @limit ->
        {:exhausted, length(loops), newest}

      not platform?(event) ->
        :start

      event.data["identity"] not in [nil, read(identity)] ->
        :start

      DateTime.compare(now, next(event, n)) != :lt ->
        :start

      true ->
        run = String.slice(newest.id, 0, 8)
        at = event.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
        next = next(event, n) |> DateTime.truncate(:second) |> DateTime.to_iso8601()

        {:wait,
         "its loop #{run} ended in a platform crash at #{at}; the watch starts it again at #{next}, or sooner on new code",
         "whose loop #{run} ended in a platform crash and starts again at #{next}"}
    end
  end

  defp next(event, n), do: DateTime.add(event.inserted_at, backoff(n))

  defp read(identity) when is_function(identity, 0), do: identity.()
  defp read(identity), do: identity

  @doc """
  Keeps one person item for each approved change of `exhausted` (`change
  => {count, newest loop}`), naming the count, the last error's first line
  and the command that runs it by hand, and closes the other `crashed:`
  items (`coding-loop/FR-326`).
  """
  @spec alert(Path.t(), keyword() | nil, map(), MapSet.t()) :: :ok
  def alert(root, config, exhausted, approved) do
    crashed = if exhausted == %{}, do: %{}, else: events(root)

    wanted =
      for {change, {n, loop}} <- exhausted, MapSet.member?(approved, change) do
        run = String.slice(loop.id, 0, 8)

        first =
          (crashed[loop.id] && crashed[loop.id].data["error"]) |> to_string() |> first_line()

        %{
          kind: "crashed",
          addressee: "person",
          change: change,
          key: "crashed:#{change}:#{loop.id}",
          reason:
            "its last #{n} loops ended in a platform crash or orphaned; the watch no longer restarts it. " <>
              "The last error: #{first}. Run it by hand with mix lagrange.loop run #{change} --from #{run}",
          evidence: "mix lagrange.loop log #{run}"
        }
      end

    root |> Inbox.sync("crashed:", wanted) |> Enum.each(&Inbox.announce(root, config, &1))
  end

  defp first_line(text), do: text |> String.split("\n", trim: true) |> List.first("")
end
