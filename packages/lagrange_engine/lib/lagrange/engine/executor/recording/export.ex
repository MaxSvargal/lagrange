defmodule Lagrange.Engine.Executor.Recording.Export do
  @moduledoc """
  Writes a finished `record` replay's recordings to repository files
  (`agents/FR-422/S3`, `agents/FR-422/S4`, `agents/FR-423`): house-tenant runs
  only, and nothing at all when any line holds a deny-listed value.
  """
  @moduledoc tier: :internal
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Evals.Replay
  alias Lagrange.Engine.Evals.Replays
  alias Lagrange.Engine.Evals.Replays.Items
  alias Lagrange.Engine.Evals.Replays.Rerun
  alias Lagrange.Engine.Executor.Recording
  alias Lagrange.Engine.Executor.Recording.Fixtures
  alias Lagrange.Engine.Executor.Recording.Secrets
  alias Lagrange.Engine.Run

  @type refusal :: %{recording: Ash.UUID.t(), part: :reply | :patch, line: pos_integer()}

  @doc """
  Exports `replay` under `to`, one directory per item and arm. Refuses a
  replay with a run outside the house tenant, and one whose recordings hold a
  deny-listed line, naming each.
  """
  @spec export(Replay.t(), keyword()) ::
          {:ok, [String.t()]}
          | {:error, {:not_house_tenant, Ash.UUID.t()}}
          | {:error, {:secret, [refusal()]}}
  def export(%Replay{} = replay, opts) do
    to = Keyword.fetch!(opts, :to)
    reason = Keyword.get(opts, :reason, "export")

    result =
      with {:ok, runs} <- house_runs(replay),
           recordings = recordings(runs),
           :ok <- clean(recordings) do
        paths = write(recordings, to)
        {:ok, [manifest(replay, runs, to) | paths]}
      end

    audit(replay, reason, result)
    result
  end

  defp house_runs(replay) do
    house = Items.house_tenant_id()

    runs =
      for pair <- Engine.replay_pairs!(replay.id, authorize?: false),
          {arm, run_id} <- [a: pair.run_a_id, b: pair.run_b_id],
          is_binary(run_id),
          {:ok, run} <- [Ash.get(Run, run_id, authorize?: false)],
          do: {pair.item_key, arm, run}

    case Enum.find(runs, fn {_item, _arm, run} -> run.tenant_id != house end) do
      nil -> {:ok, runs}
      {_item, _arm, run} -> {:error, {:not_house_tenant, run.tenant_id}}
    end
  end

  defp recordings(runs) do
    for {item, arm, run} <- runs,
        recording <- Recording.for_run(run.tenant_id, run.id),
        do: {item, arm, recording}
  end

  defp clean(recordings) do
    refusals =
      for {_item, _arm, recording} <- recordings,
          {part, lines} <- [
            reply: recording.reply_lines,
            patch: String.split(recording.effects.workspace_patch, "\n")
          ],
          line <- Secrets.scan(lines),
          do: %{recording: recording.id, part: part, line: line}

    if refusals == [], do: :ok, else: {:error, {:secret, refusals}}
  end

  defp write(recordings, to) do
    for {item, arm, recording} <- recordings do
      dir = Path.join([to, item, to_string(arm)])
      File.mkdir_p!(dir)
      path = Path.join(dir, "#{file_name(recording)}.json")

      File.write!(
        path,
        Jason.encode_to_iodata!(
          %{
            "header" => recording.header,
            "lines" => recording.reply_lines,
            "effects" => %{
              "workspace_patch" => recording.effects.workspace_patch,
              "artifact_keys" => recording.effects.artifact_keys
            }
          },
          pretty: true
        )
      )

      path
    end
  end

  defp manifest(replay, runs, to) do
    replay = Ash.load!(replay, [:golden_set], authorize?: false)
    File.mkdir_p!(to)
    path = Path.join(to, Fixtures.manifest_name())

    items =
      for {item, arm, run} <- Enum.sort_by(runs, fn {item, arm, _run} -> {item, arm} end) do
        outcome = Replays.outcome(run)

        %{
          "item" => item,
          "arm" => to_string(arm),
          "spec" => run |> Rerun.spec() |> Rerun.dump(),
          "state" => to_string(outcome.state),
          "terminal_cause" => outcome.terminal_cause && to_string(outcome.terminal_cause),
          "artifact_keys" => outcome.artifact_keys,
          "verdicts" => outcome.verdict
        }
      end

    File.write!(
      path,
      Jason.encode_to_iodata!(
        %{
          "golden_set" => replay.golden_set && replay.golden_set.name,
          "version" => replay.golden_set_version,
          "replay_id" => replay.id,
          "tenant_id" => Items.house_tenant_id(),
          "items" => items
        },
        pretty: true
      )
    )

    path
  end

  defp file_name(recording) do
    ordinal = recording.header["ordinal"] || 1
    operation = recording.header["operation"] || "call"
    digest = recording.key |> String.split(":") |> List.last() |> String.slice(0, 16)
    "#{operation}-#{ordinal}-#{digest}"
  end

  defp audit(replay, reason, result) do
    outcome =
      case result do
        {:ok, paths} -> "wrote #{length(paths)} recordings"
        {:error, {:not_house_tenant, tenant_id}} -> "refused: runs of tenant #{tenant_id}"
        {:error, {:secret, refusals}} -> "refused: #{length(refusals)} deny-listed lines"
      end

    Logger.info("recordings export of replay #{replay.id} (#{reason}): #{outcome}")
  end
end
