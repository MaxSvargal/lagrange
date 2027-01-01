defmodule Lagrange.Loop.Verdict do
  @moduledoc """
  The one owner of a failed gate or train run (`coding-loop/FR-10398`): `:code`,
  `:harness` or `:base_red`, with its cause, by ordered rules where the first match wins.
  A test template that does not build is the code's, naming its migration
  (`coding-loop/FR-10242`). Evidence the run did not give (unread memory pressure, a red naming no failure) is
  the harness's, never the coder's.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.GateClass

  @type owner :: :code | :harness | :base_red
  @type run :: %{
          optional(:exit) => integer() | nil,
          optional(:passed) => boolean(),
          optional(:log) => String.t() | nil,
          optional(:tail) => String.t() | nil,
          optional(:environment) => atom() | nil,
          optional(:failing) => [String.t()],
          optional(:findings) => [map()],
          optional(:failures) => [map()],
          optional(:pressure) => number() | nil,
          optional(:bound) => number()
        }

  @stopped ~r/ran over its wall time of \d+ s; stopped/
  @ceiling ~r/over its ceiling of|FAILED \(vm ceiling/
  @killed ~r/^\s*Killed\s*$|exit status 137\b/m
  @cold ~r/[Cc]ould not compile dependency(?: :\w+)?|Unchecked dependencies|dependency \S+ is not available|could not find an app file/
  @db ~r/DBConnection\.ConnectionError|connection not available|too many clients|too many connections|\b53300\b|free 0 of \d+|duplicate_table|42P07|relation "[^"]+" already exists/
  @mass_db ~r/Postgrex|DBConnection|disconnected|TimeoutError/
  @compile_error ~r/== Compilation error|\(CompileError\)|\(SyntaxError\)|\(TokenMissingError\)/
  @tooling ~r/Recorder\.attach|The task "[^"]+" could not be found|task \S+ could not be found/
  @timeout ~r/ExUnit\.TimeoutError|\btimed out after\b/
  @checkout ~r/DBConnection\.ConnectionError|could not checkout|connection not available/
  @seat_refused ~r/fatal: unrecognized command 'lagrange-lane-gate|Permission denied \(publickey|ssh: connect to host \S+ port \d+: Connection refused|refuses this host's key/
  @deps_fetch ~r/reference is not a tree|not our ref/
  @template_red ~r{the test template does not build(?: at (\S+\.exs))?}
  @template_lost "** (DBConnection.ConnectionError) the test template build lost its database"
  @memory_end ~r/^lane-gate: seat \d+ of \S+ ended for memory, /m
  @named [
    disk: ~r/No space left on device|\benospc\b/i,
    port: ~r/eaddrinuse|address already in use/i,
    network: ~r/nxdomain|econnrefused|ehostunreach|Could not resolve host/i,
    clock: ~r/clock skew|clock is behind|time went backwards/i,
    "rehearsal-clone": ~r/rehearsal clone .*(already exists|race)/i
  ]
  @environments %{
    disk: "disk",
    read_only: "disk",
    unreachable: "network",
    docker: "db",
    slot: "cold-build",
    build_race: "cold-build",
    not_ready: "cold-build",
    heavy_run: "admission",
    wall_time: "wall-time",
    load_red: "load-timeouts"
  }
  @shards 3
  @files 5
  @bound 30

  @doc """
  True when `log` ends a test template build that lost its database twice
  (`testing/FR-12200`): the seat's fault. A build that recovered prints the same words
  in its restart line, without the exception.
  """
  @spec template_lost?(String.t()) :: boolean()
  def template_lost?(log), do: log =~ @template_lost

  @doc "True when `log` holds the lane gate's line of a run the host ended for memory (`deployment/FR-12307`)."
  @spec memory_end?(String.t()) :: boolean()
  def memory_end?(log), do: log =~ @memory_end

  @doc "The owner and cause of `run`; a passed run is `{:code, \"green\"}`."
  @spec classify(run()) :: {owner(), String.t()}
  def classify(run) do
    log = "#{run[:log]}\n#{run[:tail]}"
    tests = GateClass.tests(log)
    env = run[:environment]

    cond do
      run[:passed] == true or (run[:exit] == 0 and Map.get(run, :failing, []) == []) ->
        {:code, "green"}

      memory_end?(log) ->
        {:harness, "oom-137"}

      log =~ "on the base branch" ->
        {:base_red, "base-red"}

      red = Regex.run(@template_red, log) ->
        {:code, "template: " <> (Enum.at(red, 1) || "migrations")}

      template_lost?(log) ->
        {:harness, "db"}

      tests == [] and log =~ @seat_refused ->
        {:harness, "seat-refused"}

      tests == [] and log =~ @deps_fetch ->
        {:harness, "deps_fetch"}

      run[:exit] == 75 or env == :heavy_run or log =~ ~r/waited \d+ min for/ ->
        {:harness, "admission"}

      log =~ "base is not the mirror's" ->
        {:harness, "stale-base"}

      run[:exit] == 137 or log =~ @ceiling or log =~ @killed ->
        {:harness, "oom-137"}

      run[:exit] == 124 or env == :wall_time or log =~ @stopped ->
        {:harness, "wall-time"}

      tests == [] and log =~ @cold ->
        {:harness, "cold-build"}

      log =~ @db and length(tests) < 15 and run[:failures] == nil ->
        {:harness, "db"}

      named = @environments[env] || named(log, tests) ->
        {:harness, named}

      length(tests) >= 30 or (length(tests) >= 15 and log =~ @mass_db) ->
        {:harness, "mass-failure"}

      tests != [] and 2 * Enum.count(tests, & &1["timed_out"]) >= length(tests) ->
        {:harness, "load-timeouts"}

      env != nil ->
        {:harness, to_string(env)}

      failures = run[:failures] ->
        train(failures, run[:pressure], run[:bound] || @bound)

      tests != [] ->
        {:code, tests |> Enum.map(& &1["test"]) |> Enum.uniq() |> Enum.join(",")}

      log =~ @compile_error ->
        {:code, "compile"}

      log =~ @tooling ->
        {:harness, "tooling"}

      Map.get(run, :failing, []) != [] ->
        {:code, Enum.join(run.failing, ",")}

      Map.get(run, :findings, []) != [] ->
        {:code, "findings"}

      true ->
        {:harness, "unknown"}
    end
  end

  @doc "The words of `log` that say its build broke before the tree's own steps, or nil."
  @spec broken_build(String.t()) :: String.t() | nil
  def broken_build(log), do: with([words] <- Regex.run(@cold, log), do: words)

  @doc "Whether the failed `check` of a gate is the harness's, read with the log file it names."
  @spec harness?(map()) :: boolean()
  def harness?(check),
    do: match?({:harness, _}, classify(check |> Map.put(:log, log(check)) |> Map.delete(:tail)))

  @doc "The text a gate `check` is classed by: its log file, then its tail."
  @spec log(map()) :: String.t()
  def log(check),
    do: GateClass.read(Map.get(check, :log)) <> "\n" <> (Map.get(check, :tail) || "")

  defp named(log, tests) do
    log = log |> unrouted() |> failures(tests)
    Enum.find_value(@named, fn {name, re} -> if log =~ re, do: to_string(name) end)
  end

  # A heavy-run route line, or the rerun's wait for a seat, names the seats
  # that did not answer; their errors are not the gate's cause.
  defp unrouted(log),
    do: String.replace(log, ~r/^\s*(route |no seat came under its ceiling)[^\n]*$/m, "")

  defp failures(log, []), do: log

  defp failures(log, _tests),
    do: log |> String.split(~r/^\s*\d+\) test /m, parts: 2) |> List.last()

  defp train([], _pressure, _bound), do: {:harness, "unknown"}

  defp train(failures, pressure, bound) do
    shards = failures |> Enum.map(& &1["shard"]) |> Enum.uniq() |> length()
    files = failures |> Enum.map(& &1["file"]) |> Enum.uniq() |> length()

    other =
      Enum.reject(failures, &("#{&1["message"]}" =~ @timeout or "#{&1["message"]}" =~ @checkout))

    cond do
      other != [] ->
        {:code,
         "#{length(other)} failures are neither timeouts nor checkout errors " <>
           "(#{Enum.map_join(other, ", ", & &1["file"])})"}

      shards < @shards or files < @files ->
        {:code, "timeouts and checkout errors too narrow for a host fault"}

      not is_number(pressure) ->
        {:harness, "pressure-unread"}

      pressure < bound ->
        {:code, "the seat was calm"}

      true ->
        {:harness, "memory thrash"}
    end
  end
end
