defmodule Lagrange.Loop.Steward.Audit do
  @moduledoc """
  The steward's audit trail, written by its runner and never by the model
  (`coding-loop/FR-365`, design D7): one ledger `decision` of actor
  `steward` before an action and one after (`coding-loop/FR-707`), with
  `what`, `why`, `evidence`, `undo` and `repo`, and the same two as
  `steward` rows of the verdict stream. Every row carries `Acted-By:
  steward` (`coding-loop/FR-366`). The file at `path/1` is the view
  `view decisions --actor steward` renders.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Store.LedgerEntry
  alias Lagrange.Loop.Verdicts

  @default "/var/lib/lagrange/steward/decisions.tsv"
  @mark "Acted-By: steward"
  @cut 300

  @doc "The decision view's path: `opts[:log]`, else the host's default."
  @spec path(keyword()) :: Path.t()
  def path(opts), do: opts[:log] || @default

  @doc "The mark every row and commit of the steward carries."
  @spec mark() :: String.t()
  def mark, do: @mark

  @doc """
  Writes the decision of `phase` (`start` or `result`) for `entry` acting
  on `trigger` to the ledger and the stream of `ctx`.
  """
  @spec row(map(), String.t(), map(), map(), map()) :: :ok
  def row(ctx, phase, entry, trigger, fields) do
    what = "#{phase} #{entry.action}: #{fields[:what]}"
    why = "trigger #{trigger["id"]}; policy entry #{entry.id}"
    evidence = "#{fields[:evidence]}; #{@mark}"

    decide(
      ctx,
      "steward:#{entry.id}:#{trigger["id"]}:#{fields[:attempt]}/#{phase}",
      what,
      why,
      evidence,
      fields[:undo] || undo(entry.action)
    )

    Verdicts.append(ctx.stream, %{
      "row" => "steward",
      "id" => "steward:#{entry.id}:#{trigger["id"]}:#{fields[:attempt]}/#{phase}",
      "repo" => ctx.repo,
      "phase" => phase,
      "trigger" => trigger["id"],
      "entry" => entry.id,
      "action" => to_string(entry.action),
      "what" => cut(to_string(fields[:what])),
      "acted_by" => "steward",
      "at" => DateTime.to_iso8601(ctx.now)
    })

    :ok
  end

  @doc """
  Writes a ledger decision `what` of the run itself for the repository of
  `ctx`, one no policy entry or trigger takes, such as a missing checkout
  (`coding-loop/FR-620`).
  """
  @spec note(map(), String.t()) :: :ok | {:error, String.t()}
  def note(ctx, what) do
    decide(
      ctx,
      "steward:note:#{ctx.repo}:#{System.unique_integer([:positive])}",
      what,
      "the steward's run over the policy #{ctx.policy_path}",
      @mark,
      "nothing to undo"
    )
  end

  @doc """
  Writes the ledger decision of a shadow pass's `record`
  (`coding-loop/FR-497`); a shadow writes no stream row. A decision it
  cannot write is `{:error, reason}`, so the records still print; a pass
  with no log (`coding-loop/FR-1883`) is `:none`.
  """
  @spec shadow(map(), map()) :: :ok | :none | {:error, String.t()}
  def shadow(%{log: nil}, _record), do: :none

  def shadow(ctx, record) do
    why =
      if record.entry,
        do: "trigger #{record.trigger}; policy entry #{record.entry}; #{record.why}",
        else: record.why

    decide(
      ctx,
      "steward:shadow:#{record.entry}:#{record.trigger}:#{System.unique_integer([:positive])}",
      "shadow #{record.action}: #{record.outcome}",
      why,
      "shadow: true; nothing ran; command: #{record.command}; main #{record.main || "none"}; #{@mark}",
      "nothing ran"
    )
  end

  defp decide(ctx, key, what, why, evidence, undo) do
    data =
      Map.new(
        [what: what, why: why, evidence: evidence, undo: undo],
        fn {k, v} -> {to_string(k), clean(v)} end
      )
      |> Map.merge(%{
        "actor" => "steward",
        "repo" => ctx.repo,
        "change" => nil,
        "task" => nil,
        "requirement" => nil
      })

    LedgerEntry
    |> Ash.Changeset.for_create(:write, %{
      repo_root: ctx.root,
      kind: "decision",
      key: key,
      text: String.slice(data["what"], 0, 280),
      data: data,
      person: "steward",
      surface: "steward"
    })
    |> Ash.create()
    |> case do
      {:ok, _} -> :ok
      {:error, error} -> {:error, Exception.message(error)}
    end
  end

  defp clean(value), do: value |> to_string() |> String.replace(~r/[\t\r\n]+/, " ") |> cut()

  defp cut(text), do: String.slice(text, 0, @cut)

  defp undo(:land), do: "revert the merge on main and push main and green"
  defp undo(:deploy), do: "deploy the previous refs/deploy/staging or run mix host.rollback"
  defp undo(:approve), do: "revert the approval commit"
  defp undo(:converge), do: "converge the host from the previous inventory commit"
  defp undo(:answer), do: "answer the run again"
  defp undo(:close), do: "start the change's task again; the close withdrew its run"
  defp undo(:rerun), do: "nothing to undo; a rerun writes only a row"
end
