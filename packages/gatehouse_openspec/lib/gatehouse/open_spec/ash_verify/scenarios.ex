defmodule Gatehouse.OpenSpec.AshVerify.Scenarios do
  @moduledoc """
  Grades a contract's `scenarios:` by running the tests that carry each id
  as a `scenario:` tag (`verification/FR-1080`). A test must sit inside the
  change directory. Each app runs once with every id it holds, reported by
  `LagrangeTestKit.ScenarioReport`; a run whose rows do not explain its exit
  is narrowed per file, then per scenario. A scenario that failed in a group
  is re-run alone, and one that then passes is listed `order_dependent`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.AshVerify.Solo

  @type verdict :: :passed | {:failed, String.t()} | {:ungradeable, String.t()}
  @type isolation :: %{order_dependent: [String.t()], unconfirmed: [String.t()]}

  @doc """
  `{verdicts, isolation}` for the contract's scenarios under `dir`. Options:
  `:root`, `:app` (the app of a scenario naming none; `nil`, the root),
  `:trees`, `:parallel`, `:solo_task`, `:isolate`, `:isolate_limit`,
  `:previous_passed` and `:runner`, standing in for `System.cmd("mix", ...)`.
  """
  @spec run(Path.t(), map(), keyword()) :: {%{String.t() => verdict()}, isolation()}
  def run(dir, contract, opts \\ []) do
    ctx = context(opts)

    {refused, runnable} =
      for %{"id" => id} = scenario when is_binary(id) <- List.wrap(contract["scenarios"]),
          reduce: {%{}, []} do
        {refused, runnable} ->
          case locate(dir, scenario, ctx) do
            {:ok, app_dir, file} -> {refused, [{app_dir, {file, id}} | runnable]}
            refusal -> {Map.put(refused, id, refusal), runnable}
          end
      end

    runnable = Enum.reverse(runnable)

    grouped =
      runnable
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> on_apps(ctx, fn {app_dir, pairs} -> grade_group(app_dir, pairs, ctx) end)

    {verdicts, isolation} = isolate(grouped, runnable, opts, ctx)
    {Map.merge(refused, verdicts), isolation}
  end

  defp context(opts) do
    root = Keyword.get(opts, :root, ".")
    deps = Path.join(root, "deps")

    %{
      runner: Keyword.get(opts, :runner, &System.cmd("mix", &1, &2)),
      root: root,
      app: Keyword.get(opts, :app),
      trees: Keyword.get(opts, :trees, ["."]),
      parallel: Keyword.get(opts, :parallel, false),
      solo_task: Keyword.get(opts, :solo_task),
      deps_env: if(File.dir?(deps), do: [{"MIX_DEPS_PATH", Path.expand(deps)}], else: [])
    }
  end

  @doc "`:parallel` when apps may run side by side and there are two or more, else `:serial`."
  @spec plan(map(), boolean()) :: :parallel | :serial
  def plan(groups, parallel?),
    do: if(parallel? and map_size(groups) > 1, do: :parallel, else: :serial)

  defp on_apps(groups, ctx, fun) do
    results =
      case plan(groups, ctx.parallel) do
        :parallel ->
          groups |> Enum.map(&Task.async(fn -> fun.(&1) end)) |> Task.await_many(:infinity)

        :serial ->
          Enum.map(groups, fun)
      end

    Enum.reduce(results, %{}, &Map.merge(&2, &1))
  end

  defp isolate(grouped, runnable, opts, ctx) do
    verdicts = Map.new(grouped, fn {id, {verdict, _origin}} -> {id, verdict} end)

    failed =
      for {_app_dir, {_file, id}} <- runnable,
          match?({{:failed, _}, :group}, grouped[id]),
          uniq: true,
          do: id

    {rerun, unconfirmed} = select_reruns(failed, opts)
    where = Map.new(runnable, fn {app_dir, {file, id}} -> {id, {app_dir, file}} end)

    solo =
      rerun
      |> Enum.group_by(&elem(where[&1], 0), &{elem(where[&1], 1), &1})
      |> on_apps(ctx, fn {app_dir, pairs} -> rerun_alone(app_dir, pairs, ctx) end)

    verdicts =
      Enum.reduce(unconfirmed, Map.merge(verdicts, solo), fn id, acc ->
        Map.update!(acc, id, fn {:failed, reason} ->
          {:failed,
           reason <> "; failed beside the other scenarios, not re-run alone (--isolate-limit)"}
        end)
      end)

    {verdicts,
     %{order_dependent: Enum.filter(rerun, &(solo[&1] == :passed)), unconfirmed: unconfirmed}}
  end

  defp select_reruns(failed, opts) do
    candidates =
      case Keyword.get(opts, :isolate, "all") do
        "none" -> []
        "all" -> failed
        "regressions" -> Enum.filter(failed, &(&1 in Keyword.get(opts, :previous_passed, [])))
      end

    case Keyword.get(opts, :isolate_limit) do
      nil -> {candidates, []}
      limit -> Enum.split(candidates, limit)
    end
  end

  defp rerun_alone(app_dir, pairs, %{solo_task: task} = ctx)
       when task == nil or length(pairs) == 1,
       do:
         Map.new(pairs, fn {file, id} ->
           {id, run_tests(app_dir, [file], [id], ctx, &judge_run/2)}
         end)

  defp rerun_alone(app_dir, pairs, ctx) do
    reports =
      Path.join(System.tmp_dir!(), "solo-#{System.pid()}-#{System.unique_integer([:positive])}")

    try do
      ctx.runner.(
        [ctx.solo_task, Path.expand(app_dir), reports | Enum.map(pairs, &Solo.arg/1)],
        cd: app_dir,
        env: [{"MIX_ENV", "test"} | ctx.deps_env],
        stderr_to_stdout: true
      )

      pairs
      |> Enum.with_index()
      |> Map.new(fn {{file, id}, n} ->
        case File.read(Path.join(reports, "#{n}.status")) do
          {:ok, status} ->
            {id,
             judge_run(Path.join(reports, "#{n}.tsv"), String.to_integer(String.trim(status)))}

          {:error, _} ->
            {id, run_tests(app_dir, [file], [id], ctx, &judge_run/2)}
        end
      end)
    after
      File.rm_rf(reports)
    end
  end

  defp locate(dir, scenario, ctx) do
    with {:ok, file} <- scenario_file(dir, scenario),
         {:ok, app_dir} <- app_dir(scenario["app"] || ctx.app, ctx) do
      {:ok, app_dir, file}
    end
  end

  defp app_dir(nil, ctx), do: {:ok, ctx.root}

  defp app_dir(app, ctx) do
    case Enum.find(ctx.trees, &File.dir?(Path.join([ctx.root, &1, to_string(app)]))) do
      nil -> {:ungradeable, "no app #{app} under #{Enum.join(ctx.trees, ", ")}"}
      tree -> {:ok, Path.join([ctx.root, tree, to_string(app)])}
    end
  end

  defp scenario_file(dir, scenario) do
    case scenario["test"] do
      rel when is_binary(rel) ->
        root = Path.expand(dir)
        file = Path.expand(rel, root)

        cond do
          not String.starts_with?(file, root <> "/") -> {:ungradeable, "#{rel} is outside #{dir}"}
          not File.regular?(file) -> {:ungradeable, "#{rel} does not exist"}
          true -> {:ok, file}
        end

      _ ->
        {:ungradeable, "the scenario names no test file"}
    end
  end

  defp grade_group(app_dir, [{file, id}], ctx),
    do: %{id => {run_tests(app_dir, [file], [id], ctx, &judge_run/2), :solo}}

  defp grade_group(app_dir, pairs, ctx) do
    files = pairs |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

    case run_tests(app_dir, files, Enum.map(pairs, &elem(&1, 1)), ctx, &clean_rows/2) do
      {:ok, rows} ->
        rows |> split_by_file(pairs) |> Map.new(fn {id, verdict} -> {id, {verdict, :group}} end)

      :unclear ->
        groups =
          if length(files) > 1,
            do: pairs |> Enum.group_by(&elem(&1, 0)) |> Map.values(),
            else: Enum.map(pairs, &[&1])

        Enum.reduce(groups, %{}, &Map.merge(&2, grade_group(app_dir, &1, ctx)))
    end
  end

  defp run_tests(app_dir, files, ids, ctx, judge) do
    report =
      Path.join(
        System.tmp_dir!(),
        "scenario-#{System.pid()}-#{System.unique_integer([:positive])}.tsv"
      )

    only = Enum.flat_map(ids, &["--only", "scenario:#{&1}"])

    try do
      {_output, status} =
        ctx.runner.(
          ["test" | files] ++ ["--formatter", Solo.formatter() | only],
          cd: app_dir,
          env: [{"MIX_ENV", "test"}, {"LOOP_REPORT", report} | ctx.deps_env],
          stderr_to_stdout: true
        )

      judge.(report, status)
    after
      File.rm(report)
    end
  end

  defp clean_rows(report, status) do
    rows = report |> read_rows()
    complete? = match?(["summary", _, _, _, _, _, "COMPLETE"], List.last(rows))

    explained? =
      status == 0 or
        Enum.any?(
          rows,
          &match?(["test", _, _, state | _] when state in ["failed", "invalid"], &1)
        )

    if complete? and explained?, do: {:ok, rows}, else: :unclear
  end

  defp read_rows(report) do
    case File.read(report) do
      {:ok, body} -> body |> String.split("\n", trim: true) |> Enum.map(&String.split(&1, "\t"))
      {:error, _} -> []
    end
  end

  defp split_by_file(rows, pairs) do
    pairs
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.reduce(%{}, fn {file, ids}, acc ->
      own = Enum.filter(rows, &match?(["test", _, _, _, _, _, ^file | _], &1))
      Map.merge(acc, split_report(own, ids))
    end)
  end

  @doc """
  The verdict of one run from its report and exit status. No report, an
  empty one, or one with no final `COMPLETE` summary row is ungradeable.
  """
  @spec judge_run(Path.t(), integer()) :: verdict()
  def judge_run(report, status) do
    case File.read(report) do
      {:error, _} ->
        {:ungradeable, "the test run wrote no report (exit #{status})"}

      {:ok, body} ->
        case body |> String.split("\n", trim: true) |> List.last() do
          nil ->
            {:ungradeable,
             "the test run wrote an empty report (exit #{status}); the usual cause is " <>
               "that the scenario's test file did not compile"}

          last ->
            last |> String.split("\t") |> judge_summary(status)
        end
    end
  end

  defp judge_summary(["summary", total, failed, excluded, skipped, invalid, "COMPLETE"], status) do
    [total, failed, excluded, skipped, invalid] =
      Enum.map([total, failed, excluded, skipped, invalid], &String.to_integer/1)

    executed = total - excluded - skipped

    cond do
      executed < 1 -> {:ungradeable, "no test carries the tag for this scenario"}
      failed > 0 -> {:failed, "#{failed} of #{executed} failed"}
      invalid > 0 -> {:failed, "#{invalid} of #{executed} could not run (setup failed)"}
      status != 0 -> {:failed, "every test passed but the run exited #{status}"}
      true -> :passed
    end
  end

  defp judge_summary(_row, status),
    do: {:ungradeable, "the test report has no COMPLETE row; the run died (exit #{status})"}

  @doc """
  One grouped run's rows split into one verdict per id. A row counts for an
  id only when ExUnit's own filter would run it under `--only scenario:<id>`.
  """
  @spec split_report([[String.t()]], [String.t()]) :: %{String.t() => verdict()}
  def split_report(rows, ids) do
    tests = for ["test", _module, _name, state, _quarantine, tag | _] <- rows, do: {state, tag}

    Map.new(ids, fn id ->
      own = for {state, tag} <- tests, carries?(tag, id), do: state
      {id, judge_summary(summary_of(own), 0)}
    end)
  end

  defp carries?(tag, id) do
    tags = %{test: true, scenario: if(tag == "-", do: nil, else: tag)}
    ExUnit.Filters.eval([scenario: id], [:test], tags, []) == :ok
  end

  defp summary_of(states) do
    counts =
      for state <- ~w(failed excluded skipped invalid), do: Enum.count(states, &(&1 == state))

    ["summary"] ++ Enum.map([length(states) | counts], &to_string/1) ++ ["COMPLETE"]
  end
end
