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
  """
  @moduledoc tier: :internal
  use GenServer

  @doc """
  Opens the report at the destination path: `LOOP_REPORT` (or `loop_report:`
  in the ExUnit configuration); unset, it records nothing. Rows are appended,
  because an umbrella `mix test` starts one formatter per app.
  """
  @impl true
  def init(opts) do
    case Keyword.get(opts, :loop_report) || LagrangeTestKit.Env.get("LOOP_REPORT") do
      path when path in [nil, ""] ->
        {:ok, :disabled}

      path ->
        File.mkdir_p!(Path.dirname(path))
        {:ok, device} = File.open(path, [:append, :utf8])
        {:ok, %{device: device, counts: %{}}}
    end
  end

  @doc """
  Writes a `test` row per finished test and the `summary` row at the suite's end.

  - `<scenario>` is `test.tags[:scenario]` when it is a binary, `inspect/1` of
    it when it is anything else, and `-` when the test has none.
  - `<quarantine>` is `quarantine` when the test carries a truthy
    `:quarantine` tag, `-` otherwise.
  - `<file>` is the test's absolute path (`test.tags[:file]`), `-` when
    there is none.
  """
  @impl true
  def handle_cast(_event, :disabled), do: {:noreply, :disabled}

  def handle_cast({:test_finished, %ExUnit.Test{} = test}, state) do
    state_name = state_name(test.state)

    row(state.device, [
      "test",
      inspect(test.module),
      to_string(test.name),
      state_name,
      quarantined(test.tags),
      scenario(test.tags),
      file(test.tags)
    ])

    {:noreply, update_in(state.counts, &Map.update(&1, state_name, 1, fn n -> n + 1 end))}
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

    # ⚠️ Closed here: `terminate/2` is not guaranteed to run.
    File.close(state.device)
    {:noreply, %{state | device: :closed}}
  end

  def handle_cast(_event, state), do: {:noreply, state}

  defp state_name(nil), do: "passed"
  defp state_name({:failed, _}), do: "failed"
  defp state_name({:excluded, _}), do: "excluded"
  defp state_name({:skipped, _}), do: "skipped"
  defp state_name({:invalid, _}), do: "invalid"
  defp state_name(_), do: "unknown"

  defp quarantined(%{quarantine: q}) when q not in [nil, false], do: "quarantine"
  defp quarantined(_), do: "-"

  defp scenario(%{scenario: id}) when is_binary(id), do: id
  defp scenario(%{scenario: nil}), do: "-"
  defp scenario(%{scenario: other}), do: inspect(other)
  defp scenario(_), do: "-"

  defp file(%{file: file}) when is_binary(file), do: file
  defp file(_), do: "-"

  defp row(:closed, _fields), do: :ok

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
