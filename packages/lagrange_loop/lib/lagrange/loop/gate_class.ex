defmodule Lagrange.Loop.GateClass do
  @moduledoc """
  The class and cause of a gate run, by ordered rules where the first match
  wins, and the gate time report by class (`coding-loop/FR-1925`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Event

  @type t :: %{class: String.t(), cause: String.t(), tests: [map()]}

  @test_steps ~r/test|affected|suite|prepush/
  @failure_head ~r/^\s*\d+\) test /m
  @location ~r/([\w.\/-]+_test\.exs):(\d+)/
  @timed_out ~r/ExUnit\.TimeoutError|timed out after/
  @db ~r/DBConnection\.ConnectionError|connection not available|too many clients|free 0 of \d+|duplicate_table|42P07|relation "[^"]+" already exists/
  @mass_db ~r/Postgrex|DBConnection|disconnected|TimeoutError/
  @cold ~r/could not compile dependency|Unchecked dependencies|dependency \S+ is not available|the dependency \S+ is not available|could not find an app file/
  @compile_error ~r/== Compilation error|\(CompileError\)|\(SyntaxError\)|\(TokenMissingError\)/
  @tooling ~r/Recorder\.attach|The task "[^"]+" could not be found|task \S+ could not be found/
  @named [
    disk: ~r/No space left on device|\benospc\b/i,
    port: ~r/eaddrinuse|address already in use/i,
    network: ~r/nxdomain|econnrefused|ehostunreach|Could not resolve host/i,
    clock: ~r/clock skew|clock is behind|time went backwards/i,
    "rehearsal-clone": ~r/rehearsal clone .*(already exists|race)/i
  ]
  @environments %{
    disk: "disk",
    unreachable: "network",
    docker: "db",
    read_only: "disk",
    slot: "cold-build",
    build_race: "cold-build",
    not_ready: "cold-build",
    heavy_run: "admission"
  }

  @doc """
  The class of one gate run. `run` holds `:exit`, `:passed`, `:environment`,
  `:failing` (the failed steps) and `:log` (its text); `:others`, the
  failed tests of other changes' runs, decides `flaky`.
  """
  @spec classify(map()) :: t()
  def classify(run) do
    log = run[:log] || ""
    tests = tests(log)
    failing = run[:failing] || []
    env = run[:environment]
    {class, cause} = rule(run, env, failing, tests, log)
    %{class: class, cause: cause, tests: tests}
  end

  defp rule(%{exit: 0}, _env, _failing, _tests, _log), do: {"green", "green"}

  defp rule(run, env, failing, tests, log) do
    cond do
      run[:exit] == 75 or env == :heavy_run or log =~ ~r/waited \d+ min for/ ->
        {"harness", "admission"}

      log =~ "base is not the mirror's" ->
        {"harness", "stale-base"}

      log =~ "on the base branch" ->
        {"harness", "base-red"}

      log =~ @db and length(tests) < 15 ->
        {"harness", "db"}

      tests == [] and (log =~ @cold or env in [:slot, :build_race, :not_ready]) ->
        {"harness", "cold-build"}

      named = named(env, unrouted(failures(log, tests))) ->
        {"harness", named}

      length(tests) >= 30 or (length(tests) >= 15 and log =~ @mass_db) ->
        {"harness", "mass-failure"}

      env == :wall_time ->
        {"harness", "wall-time"}

      failing != [] and tests == [] and not (log =~ @compile_error) and
          not Enum.any?(failing, &(&1 =~ @test_steps)) ->
        {"lint", Enum.join(failing, ",")}

      tests != [] and 2 * Enum.count(tests, & &1["timed_out"]) >= length(tests) ->
        {"harness", "load-timeouts"}

      env == :load_red ->
        {"harness", "load-timeouts"}

      tests != [] and Enum.all?(tests, &MapSet.member?(run[:others] || MapSet.new(), &1["test"])) ->
        {"flaky", names(tests)}

      tests != [] ->
        {"defect", names(tests)}

      log =~ @compile_error ->
        {"defect", "compile"}

      log =~ @tooling ->
        {"harness", "tooling"}

      failing != [] and env == nil ->
        {"lint", Enum.join(failing, ",")}

      true ->
        {"harness", "unknown"}
    end
  end

  # A heavy-run route line, or the rerun's wait for a seat, names the seats
  # that did not answer; their errors are not the gate's cause.
  defp unrouted(log),
    do: String.replace(log, ~r/^\s*(route |no seat came under its ceiling)[^\n]*$/m, "")

  # Failed tests name the red's text: what passing tests logged before them is not its cause.
  defp failures(log, []), do: log
  defp failures(log, _tests), do: log |> String.split(@failure_head, parts: 2) |> List.last()

  defp named(env, log) do
    Map.get(@environments, env) ||
      Enum.find_value(@named, fn {name, re} -> if log =~ re, do: to_string(name) end)
  end

  @doc "Whether `cause` is one a pattern found in the log names, not the gate's environment."
  @spec named?(String.t() | nil) :: boolean()
  def named?(cause), do: cause in Enum.map(Keyword.keys(@named), &to_string/1)

  defp names(tests), do: tests |> Enum.map(& &1["test"]) |> Enum.uniq() |> Enum.join(",")

  @doc "The failed tests an ExUnit log names, each `%{\"test\", \"timed_out\"}`."
  @spec tests(String.t()) :: [map()]
  def tests(log) do
    log
    |> String.split(@failure_head)
    |> Enum.drop(1)
    |> Enum.flat_map(fn block ->
      case Regex.run(@location, block) do
        [_, file, line] ->
          [%{"test" => Path.basename(file) <> ":" <> line, "timed_out" => block =~ @timed_out}]

        nil ->
          []
      end
    end)
    |> Enum.uniq_by(& &1["test"])
  end

  @doc "The text of the log at `path`, or the empty string."
  @spec read(Path.t() | nil) :: String.t()
  def read(path) when is_binary(path) do
    case File.read(path) do
      {:ok, text} -> text
      {:error, _} -> ""
    end
  end

  def read(_path), do: ""

  @doc """
  Gate time by day, class and cause over the last `days` before `now`, read
  only: the hours of runs on the tree and base the change's previous run of
  the same gate already judged, each run's class, and the 20 failing tests
  seen in the most distinct changes.
  """
  @spec report(Path.t(), pos_integer(), DateTime.t()) :: map()
  def report(root, days, now) do
    since = DateTime.add(now, -days * 86_400)

    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "gate_run" and inserted_at >= ^since)
      |> Ash.Query.sort(seq: :asc)
      |> Ash.read!()

    runs = Enum.map(events, &run/1)
    by_test = by_test(runs)
    runs = runs |> Enum.map(&flaky(&1, by_test)) |> repeats()

    %{
      "days" => runs |> Enum.group_by(& &1["day"]) |> Enum.sort() |> Enum.map(&day/1),
      "repeat_hours" => hours(for r <- runs, r["repeat"], do: r["seconds"]),
      "runs" => Enum.map(runs, &Map.take(&1, ~w(seq change day class cause hours repeat))),
      "tests" => top_tests(runs)
    }
  end

  defp run(%Event{data: d} = e) do
    tests = d["tests"] || if(d["exit"] == 0, do: [], else: tests(read(d["log"])))

    %{class: class, cause: cause} =
      if d["class"],
        do: %{class: d["class"], cause: d["cause"]},
        else:
          classify(%{
            exit: d["exit"],
            failing: d["failing"] || [],
            environment: environment(d["outcome"]),
            log: read(d["log"])
          })

    seconds = div(d["duration_ms"] || 0, 1000)

    %{
      "seq" => e.seq,
      "change" => e.change,
      "gate" => to_string(d["gate"]),
      "tree" => d["tree"],
      "base" => d["base"],
      "day" => e.inserted_at |> DateTime.to_date() |> Date.to_iso8601(),
      "class" => class,
      "cause" => cause,
      "tests" => tests,
      "seconds" => seconds,
      "hours" => hours([seconds])
    }
  end

  defp environment("capped"), do: :heavy_run
  defp environment(_outcome), do: nil

  defp by_test(runs) do
    for r <- runs, t <- r["tests"], reduce: %{} do
      acc -> Map.update(acc, t["test"], MapSet.new([r["change"]]), &MapSet.put(&1, r["change"]))
    end
  end

  # Rule 11 over the window: a defect whose every failed test failed in a
  # run of another change too.
  defp flaky(%{"class" => "defect", "tests" => [_ | _] = tests} = r, by_test) do
    if Enum.all?(tests, &(MapSet.size(MapSet.delete(by_test[&1["test"]], r["change"])) > 0)),
      do: %{r | "class" => "flaky", "cause" => names(tests)},
      else: r
  end

  defp flaky(r, _by_test), do: r

  defp repeats(runs) do
    {runs, _last} =
      Enum.map_reduce(runs, %{}, fn r, last ->
        key = {r["change"], r["gate"]}
        prev = last[key]
        repeat = prev != nil and prev["tree"] == r["tree"] and prev["base"] == r["base"]
        {Map.put(r, "repeat", repeat), Map.put(last, key, r)}
      end)

    runs
  end

  defp day({day, runs}) do
    %{
      "day" => day,
      "hours" => sum_by(runs, & &1["class"]),
      "causes" => sum_by(runs, &(&1["class"] <> ":" <> to_string(&1["cause"]))),
      "repeat_hours" => hours(for r <- runs, r["repeat"], do: r["seconds"])
    }
  end

  defp sum_by(runs, key) do
    runs
    |> Enum.group_by(key, & &1["seconds"])
    |> Map.new(fn {k, seconds} -> {k, hours(seconds)} end)
  end

  defp top_tests(runs) do
    runs
    |> Enum.flat_map(fn r -> Enum.map(r["tests"], &{&1, r["change"]}) end)
    |> Enum.group_by(fn {t, _c} -> t["test"] end)
    |> Enum.map(fn {test, seen} ->
      %{
        "test" => test,
        "changes" => seen |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> length(),
        "runs" => length(seen),
        "timed_out" => Enum.count(seen, fn {t, _c} -> t["timed_out"] end)
      }
    end)
    |> Enum.sort_by(&{-&1["changes"], -&1["runs"], &1["test"]})
    |> Enum.take(20)
  end

  defp hours(seconds), do: Float.round(Enum.sum(seconds) / 3600, 2)
end
