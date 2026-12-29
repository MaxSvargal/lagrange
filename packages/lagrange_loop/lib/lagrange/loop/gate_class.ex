defmodule Lagrange.Loop.GateClass do
  @moduledoc """
  The class and cause of a gate run, by ordered rules where the first match
  wins, and the gate time report by class (`coding-loop/FR-1925`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Event
  alias Lagrange.Loop.Verdict

  @type t :: %{class: String.t(), cause: String.t(), tests: [map()]}

  @test_steps ~r/test|affected|suite|prepush/
  @failure_head ~r/^\s*\d+\) test /m
  @location ~r/([\w.\/-]+_test\.exs):(\d+)/
  @timed_out ~r/ExUnit\.TimeoutError|timed out after/
  @compile_error ~r/== Compilation error|\(CompileError\)|\(SyntaxError\)|\(TokenMissingError\)/
  @named ~w(disk port network clock rehearsal-clone)
  @error ~r/\berror\b|\*\* \(|can't find|could not |^fatal:|^red: |lock mismatch|not available|no space left|connection refused|permission denied/i
  @noise ~r/^(?:route |mise WARN |lagrange-[\w-]+: |lane-gate: |\{"name"|error: Repository lacks|error: [0-9a-f]{40}\b)|\[(?:error|warning|notice|info|debug)\]/
  @token ~r/[A-Za-z0-9+=:]{40,}/
  @shown 300

  @doc """
  The class of one gate run. `run` holds `:exit`, `:passed`, `:environment`,
  `:failing` (the failed steps) and `:log` (its text); `:others`, the
  failed tests of other changes' runs, decides `flaky`. Its owner is
  `Lagrange.Loop.Verdict.classify/1`'s; a code red is split into `lint`,
  `flaky` and `defect`.
  """
  @spec of(map()) :: t()
  def of(run) do
    log = run[:log] || ""
    tests = tests(log)
    {class, cause} = rule(run, run[:failing] || [], tests, log)
    %{class: class, cause: cause, tests: tests}
  end

  defp rule(%{exit: 0}, _failing, _tests, _log), do: {"green", "green"}

  defp rule(run, failing, tests, log) do
    case Verdict.classify(Map.put(run, :log, log)) do
      {:code, _cause} -> code(run, failing, tests, log)
      {_harness_or_base, cause} -> {"harness", cause}
    end
  end

  defp code(run, failing, tests, log) do
    cond do
      failing != [] and tests == [] and not (log =~ @compile_error) and
          not Enum.any?(failing, &(&1 =~ @test_steps)) ->
        {"lint", Enum.join(failing, ",")}

      tests != [] and Enum.all?(tests, &MapSet.member?(run[:others] || MapSet.new(), &1["test"])) ->
        {"flaky", names(tests)}

      tests != [] ->
        {"defect", names(tests)}

      log =~ @compile_error ->
        {"defect", "compile"}

      true ->
        {"lint", Enum.join(failing, ",")}
    end
  end

  @doc "Whether `cause` is one a pattern found in the log names, not the gate's environment."
  @spec named?(String.t() | nil) :: boolean()
  def named?(cause), do: cause in @named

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

  @doc """
  The first error of a red (`coding-loop/FR-12242`): its `first_error` as text,
  its `signature`, and whether it lies `outside` the `touched` files. A
  harness red is read from its `log` and always lies outside; any other from
  its first finding.
  """
  @spec first_error(t(), String.t(), [map()], [String.t()]) :: map()
  def first_error(%{class: "harness", cause: cause}, log, _findings, _touched) do
    line = error_line(log) || cause
    signed(cause, line, Verdict.broken_build(log) || line, true)
  end

  def first_error(%{cause: cause}, log, findings, touched) do
    text = with [%{message: message} | _] <- findings, do: message, else: (_ -> error_line(log))
    text = String.replace(text || cause, ~r/\s+/, " ")

    named =
      if findings == [],
        do: log,
        else: Enum.map_join(findings, "\n", &"#{&1[:file]} #{&1[:message]}")

    signed(cause, text, text, not Enum.any?(touched, &names?(named, &1)))
  end

  defp signed(cause, text, key, outside),
    do: %{
      "first_error" => String.slice(text, 0, @shown),
      "signature" =>
        Gatehouse.Events.signature(cause <> ": " <> String.replace(key, @token, "<token>")),
      "outside" => outside
    }

  @doc "Whether each line of `log` is a gate's preamble, so it says nothing of the tree."
  @spec noise?(String.t()) :: boolean()
  def noise?(log),
    do: log |> String.split("\n") |> Enum.all?(&(String.trim(&1) == "" or &1 =~ @noise))

  defp error_line(log) do
    log
    |> String.splitter("\n")
    |> Enum.find(&(&1 =~ @error and not (&1 =~ @noise)))
    |> then(&(&1 && String.trim(&1)))
  end

  # A package's own run names its files from the package's directory.
  defp names?(text, path),
    do: String.contains?(text, [path, String.replace(path, ~r{^packages/[^/]+/}, "")])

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
          of(%{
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
