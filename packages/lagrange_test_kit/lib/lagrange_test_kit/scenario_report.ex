defmodule LagrangeTestKit.ScenarioReport do
  @moduledoc """
  An `ExUnit` formatter that writes one TSV row per test, naming the scenario
  each test carries, for `mix gatehouse.openspec.ash_verify` and `mix verify.change`.

      test     <module> <name> <state> <quarantine> <scenario> <file>
      summary  <total> <failed> <excluded> <skipped> <invalid> COMPLETE

  The last two test columns let one `mix test` over many scenario files be
  split into one verdict per scenario, per file. A report without the trailing
  `COMPLETE` is a run that did not finish, never an empty one.

      LOOP_REPORT=.loop/runs/report.tsv mix test --formatter LagrangeTestKit.ScenarioReport

  With `tests: [scenario_results: PATH]` in `.gatehouse.exs` it also merges
  each run into `PATH`, a JSON map of scenario id to `{"result", "at"}`
  (`testing/FR-1536`); `tests: [scenario_tags:]` names the tags that carry
  the ids, `[:scenario]` by default.
  """
  @moduledoc tier: :internal
  use GenServer

  @compile {:no_warn_undefined, [Gatehouse.Config, Gatehouse.Tests.Settings]}

  @rank %{"passed" => 0, "skipped" => 1, "invalid" => 2, "failed" => 3}
  @lock_wait_ms 30_000
  @lock_step_ms 20

  @doc """
  Opens the report at the destination path: `LOOP_REPORT` (or `loop_report:`
  in the ExUnit configuration); unset, it writes no rows. Rows are appended,
  because an umbrella `mix test` starts one formatter per app.
  `scenario_tags:`, `scenario_results:` and `gatehouse_root:` options take
  the place of the `.gatehouse.exs` settings.
  """
  @impl true
  def init(opts) do
    {tags, results} = settings(opts)

    device =
      case Keyword.get(opts, :loop_report) || LagrangeTestKit.Env.get("LOOP_REPORT") do
        path when path in [nil, ""] ->
          nil

        path ->
          File.mkdir_p!(Path.dirname(path))
          {:ok, device} = File.open(path, [:append, :utf8])
          device
      end

    if device == nil and results == nil,
      do: {:ok, :disabled},
      else: {:ok, %{device: device, counts: %{}, tags: tags, results: results, worst: %{}}}
  end

  @doc """
  Writes a `test` row per finished test and the `summary` row at the suite's end.

  - `<scenario>` is the test's scenario ids from the `scenario_tags:` tags,
    one per element of a list, joined with `,`; `-` when it has none.
  - `<quarantine>` is `quarantine` when the test carries a truthy
    `:quarantine` tag, `-` otherwise.
  - `<file>` is the test's absolute path (`test.tags[:file]`), `-` when
    there is none.
  """
  @impl true
  def handle_cast(_event, :disabled), do: {:noreply, :disabled}

  def handle_cast({:test_finished, %ExUnit.Test{} = test}, state) do
    state_name = state_name(test.state)
    ids = scenario_ids(test.tags, state.tags)

    row(state.device, [
      "test",
      inspect(test.module),
      to_string(test.name),
      state_name,
      quarantined(test.tags),
      if(ids == [], do: "-", else: Enum.join(ids, ",")),
      file(test.tags)
    ])

    {:noreply,
     state
     |> update_in([:counts], &Map.update(&1, state_name, 1, fn n -> n + 1 end))
     |> update_in([:worst], &worse(&1, ids, state_name))}
  end

  def handle_cast({:suite_finished, _times}, state) do
    counts = state.counts

    row(state.device, [
      "summary",
      to_string(counts |> Map.values() |> Enum.sum()),
      to_string(Map.get(counts, "failed", 0)),
      to_string(Map.get(counts, "excluded", 0)),
      to_string(Map.get(counts, "skipped", 0)),
      to_string(Map.get(counts, "invalid", 0)),
      "COMPLETE"
    ])

    # Closed here: `terminate/2` is not guaranteed to run.
    if state.device, do: File.close(state.device)
    if state.results, do: merge(state.results, state.worst)
    {:noreply, %{state | device: :closed, results: nil}}
  end

  def handle_cast(_event, state), do: {:noreply, state}

  defp settings(opts) do
    {tags, results} =
      if Code.ensure_loaded?(Gatehouse.Tests.Settings) do
        root = Keyword.get_lazy(opts, :gatehouse_root, &Gatehouse.Config.root/0)
        s = Gatehouse.Tests.Settings.get(root)
        {s.scenario_tags, s.scenario_results && Path.expand(s.scenario_results, root)}
      else
        {[:scenario], nil}
      end

    {Keyword.get(opts, :scenario_tags, tags), Keyword.get(opts, :scenario_results, results)}
  end

  defp scenario_ids(test_tags, names) do
    names
    |> Enum.flat_map(fn name -> List.wrap(Map.get(test_tags, name)) end)
    |> Enum.map(&id/1)
    |> Enum.uniq()
  end

  defp id(id) when is_binary(id), do: id
  defp id(other), do: inspect(other)

  defp worse(worst, ids, state_name) when is_map_key(@rank, state_name) do
    Enum.reduce(ids, worst, fn id, acc ->
      Map.update(
        acc,
        id,
        state_name,
        &if(@rank[state_name] > @rank[&1], do: state_name, else: &1)
      )
    end)
  end

  defp worse(worst, _ids, _state_name), do: worst

  defp merge(_path, worst) when worst == %{}, do: :ok

  defp merge(path, worst) do
    File.mkdir_p!(Path.dirname(path))
    lock = path <> ".lock"
    at = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    take_lock(lock, @lock_wait_ms)

    try do
      earlier =
        case File.read(path) do
          {:ok, json} -> Jason.decode!(json)
          {:error, :enoent} -> %{}
        end

      run = Map.new(worst, fn {id, result} -> {id, %{"result" => result, "at" => at}} end)
      temp = "#{path}.#{System.unique_integer([:positive])}.tmp"
      File.write!(temp, Jason.encode_to_iodata!(Map.merge(earlier, run), pretty: true))
      File.rename!(temp, path)
    after
      File.rmdir(lock)
    end
  end

  # A lock older than the wait is a run that died holding it; it is taken over.
  defp take_lock(lock, left) do
    case File.mkdir(lock) do
      :ok ->
        :ok

      {:error, :eexist} when left > 0 ->
        Process.sleep(@lock_step_ms)
        take_lock(lock, left - @lock_step_ms)

      {:error, :eexist} ->
        File.rmdir(lock)
        take_lock(lock, @lock_wait_ms)
    end
  end

  defp state_name(nil), do: "passed"
  defp state_name({:failed, _}), do: "failed"
  defp state_name({:excluded, _}), do: "excluded"
  defp state_name({:skipped, _}), do: "skipped"
  defp state_name({:invalid, _}), do: "invalid"
  defp state_name(_), do: "unknown"

  defp quarantined(%{quarantine: q}) when q not in [nil, false], do: "quarantine"
  defp quarantined(_), do: "-"

  defp file(%{file: file}) when is_binary(file), do: file
  defp file(_), do: "-"

  defp row(device, _fields) when device in [nil, :closed], do: :ok

  defp row(device, fields) do
    IO.write(device, Enum.map_join(fields, "\t", &escape/1) <> "\n")
  end

  # ⚠️ A tab or newline in a test name would change the row's field count.
  defp escape(field) do
    field
    |> String.replace("\t", "\\t")
    |> String.replace("\n", "\\n")
  end
end
