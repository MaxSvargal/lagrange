defmodule Lagrange.Loop.Steward.Shadow do
  @moduledoc """
  The verbs and records of a shadow pass (`coding-loop/FR-497`, design D2
  and D4). As a `Lagrange.Loop.Steward.Actions` over the pass's own actions
  module (`opts[:actions]`, else `Lagrange.Loop.Steward.HostActions`), it
  sends the read-only callbacks, the model's pick and a converge's check,
  to that module, and each verb that changes something returns the command
  it would run and never calls it. Each decision of the pass is a record,
  logged as one decision-log row.
  """
  @moduledoc tier: :internal

  @behaviour Lagrange.Loop.Steward.Actions

  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Steward.{Audit, Budget, HostActions, Repository}

  @type t :: %{
          entry: String.t() | nil,
          trigger: String.t() | nil,
          repo: String.t(),
          main: String.t() | nil,
          action: atom(),
          kind: :act | :escalate | :fail | :skip | :note,
          outcome: String.t(),
          command: String.t(),
          why: String.t(),
          log: :ok | :none | {:error, String.t()}
        }

  @impl true
  def land(trigger, ctx), do: would(:land, trigger, ctx)
  @impl true
  def rerun(trigger, ctx), do: would(:rerun, trigger, ctx)
  @impl true
  def deploy(trigger, ctx), do: would(:deploy, trigger, ctx)
  @impl true
  def approve(trigger, ctx), do: would(:approve, trigger, ctx)
  @impl true
  def answer(trigger, text, ctx), do: would({:answer, text}, trigger, ctx)
  @impl true
  def converge(trigger, ctx), do: would(:converge, trigger, ctx)
  @impl true
  def close(trigger, reason, ctx), do: would({:close, reason}, trigger, ctx)

  @impl true
  def choose(trigger, options, ctx), do: inner(ctx).choose(trigger, options, ctx)
  @impl true
  def converge_check(trigger, ctx), do: inner(ctx).converge_check(trigger, ctx)

  @impl true
  def command(verb, trigger, ctx) do
    inner = inner(ctx)

    if Code.ensure_loaded?(inner) and function_exported?(inner, :command, 3),
      do: inner.command(verb, trigger, ctx),
      else: fallback(verb, trigger)
  end

  @doc """
  The result `{key, {:shadow, record}}` of the decision on `trigger` by
  `entry` (nil for one about the whole pass), with `fields` `kind`,
  `outcome`, `command` and `why`, after its decision-log row.
  """
  @spec record(map(), String.t(), map() | nil, map() | nil, map()) :: {String.t(), {:shadow, t()}}
  def record(ctx, key, entry, trigger, fields) do
    record =
      Map.merge(
        %{
          entry: entry && entry.id,
          trigger: trigger && trigger["id"],
          repo: ctx.repo,
          main: main(ctx.root),
          action: if(entry, do: entry.action, else: :pass),
          command: "none"
        },
        fields
      )

    {key, {:shadow, Map.put(record, :log, Audit.shadow(ctx, record))}}
  end

  @doc "The standard-output line of `record` (design D6)."
  @spec line(t()) :: String.t()
  def line(%{entry: nil} = record),
    do: "shadow: #{record.outcome}; why: #{record.why}; #{read(record)}"

  def line(record),
    do:
      "shadow #{record.entry} on #{record.trigger}: #{record.outcome}; " <>
        "command: #{record.command}; why: #{record.why}; #{read(record)}"

  # FR-623: the repository and the commit of the main its checkout held.
  defp read(%{repo: repo, main: main}), do: "repository #{repo}, main #{main || "none"}"

  defp main(root), do: if(File.dir?(root), do: Git.commit(root, Repository.main(root)))

  @doc """
  The closing line of a shadow pass over `records` (design D6), counted by
  their kind.
  """
  @spec summary([t()]) :: String.t()
  def summary(records) do
    n = Enum.frequencies_by(records, & &1.kind)

    "shadow pass: #{n[:act] || 0} would act, #{n[:escalate] || 0} would escalate, " <>
      "#{n[:fail] || 0} would fail, #{n[:skip] || 0} skipped; nothing ran"
  end

  @doc "The hold's record before the pass's own (design D5), none when not held."
  @spec held(map(), String.t() | nil) :: [{String.t(), {:shadow, t()}}]
  def held(_ctx, nil), do: []

  def held(ctx, held) do
    [
      record(ctx, "paused", nil, nil, %{
        kind: :note,
        outcome: "held: #{held}",
        why: "an act pass takes nothing while held; the records after this one assume it lifted"
      })
    ]
  end

  @doc "The record of an escalation the pass would raise, as `record/5`."
  @spec escalated(map(), String.t(), map() | nil, map() | nil, String.t(), String.t()) ::
          {String.t(), {:shadow, t()}}
  def escalated(ctx, key, entry, trigger, outcome, why),
    do: record(ctx, key, entry, trigger, %{kind: :escalate, outcome: outcome, why: why})

  @doc "The record of `entry`'s would-be action on `trigger`, from what its verb returned."
  @spec acted(map(), String.t(), map(), map(), {:ok, map()} | {:error, term()}) ::
          {String.t(), {:shadow, t()}}
  def acted(ctx, key, entry, trigger, {:ok, done}) do
    record(ctx, key, entry, trigger, %{
      kind: :act,
      outcome: done.result,
      command: done.command,
      why: "entry #{entry.id} allows it and its checks hold" <> usage_note(done[:usage])
    })
  end

  def acted(ctx, key, entry, trigger, {:error, reason}) do
    why = if is_binary(reason), do: reason, else: inspect(reason)
    record(ctx, key, entry, trigger, %{kind: :fail, outcome: "would fail", why: why})
  end

  @doc """
  The pass's in-memory `state` after the would-be action under `key`
  (design D3): done and its model usage spent, or one more try. It is
  never saved.
  """
  @spec remember(map(), String.t(), {:ok, map()} | {:error, term()}, map(), map()) :: map()
  def remember(state, key, {:ok, done}, _trigger, ctx),
    do: state |> put_in(["done", key], done.result) |> Budget.spend(ctx.now, done[:usage])

  def remember(state, key, {:error, _}, trigger, ctx),
    do:
      Budget.tried(state, key, ctx.rows, trigger, Budget.tries(state, key, ctx.rows, trigger) + 1)

  defp usage_note(%{} = usage) do
    turns = usage[:turns] || 0

    "; the model's pick took #{turns} model #{if turns == 1, do: "turn", else: "turns"}, " <>
      "#{usage[:tokens] || 0} tokens"
  end

  defp usage_note(_), do: ""

  defp would(verb, trigger, ctx),
    do: {:ok, %{command: command(verb, trigger, ctx), result: outcome(verb)}}

  defp outcome({:answer, text}), do: "would answer #{inspect(text)}"
  defp outcome({:close, reason}), do: "would close: #{reason}"
  defp outcome(verb), do: "would #{verb}"

  defp fallback({:answer, text}, trigger), do: "answer #{inspect(text)} on #{trigger["id"]}"
  defp fallback({:close, reason}, trigger), do: "close #{trigger["id"]}: #{reason}"
  defp fallback(verb, trigger), do: "#{verb} on #{trigger["id"]}"

  defp inner(ctx), do: ctx.opts[:actions] || HostActions
end
