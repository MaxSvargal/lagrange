defmodule Lagrange.Engine.Feed do
  @moduledoc """
  A run's live projection, folded from its events in `seq` order
  (`agents/FR-460`).
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Feed.Gate
  alias Lagrange.Engine.Feed.Stage
  alias Lagrange.Engine.Port.EventView
  alias Lagrange.Engine.Port.RunView
  alias Lagrange.Engine.Run

  @enforce_keys [:run, :status]
  defstruct [
    :run,
    :status,
    :gate,
    :cost,
    stages: [],
    stage_index: %{},
    artifacts: %{},
    decided: [],
    cursor: 0,
    pending: %{},
    terminated?: false
  ]

  @type artifact :: %{id: String.t(), stage_id: String.t() | nil}

  @type t :: %__MODULE__{
          run: RunView.t(),
          status: atom(),
          stages: [Stage.t()],
          stage_index: %{optional(String.t()) => non_neg_integer()},
          gate: Gate.t() | nil,
          artifacts: %{optional(atom() | String.t()) => [artifact()]},
          cost: Decimal.t() | nil,
          decided: [atom() | String.t()],
          cursor: non_neg_integer(),
          pending: %{optional(pos_integer()) => EventView.t()},
          terminated?: boolean()
        }

  @spec init(RunView.t()) :: t()
  def init(%RunView{} = run), do: %__MODULE__{run: run, status: run.state}

  @spec cursor(t()) :: non_neg_integer()
  def cursor(%__MODULE__{cursor: cursor}), do: cursor

  @spec replay(RunView.t(), [EventView.t()]) :: t()
  def replay(%RunView{} = run, events), do: Enum.reduce(events, init(run), &absorb(&2, &1))

  @doc "Whether the run has reached a terminal state or reported its terminal event."
  @spec ended?(t()) :: boolean()
  def ended?(%__MODULE__{terminated?: true}), do: true
  def ended?(%__MODULE__{status: status}), do: status in Run.terminal_states()

  @doc "The role of the newest stage started, or `nil` once the run has ended."
  @spec stage_role(t()) :: atom() | String.t() | nil
  def stage_role(%__MODULE__{stages: []}), do: nil

  def stage_role(%__MODULE__{} = feed),
    do: if(ended?(feed), do: nil, else: List.last(feed.stages).role)

  @doc "Whether a gate of `kind` was decided on this run."
  @spec decided?(t(), atom()) :: boolean()
  def decided?(%__MODULE__{decided: decided}, kind), do: kind in decided

  @doc "Takes one event; another run's, or one at or below the cursor, changes nothing."
  @spec absorb(t(), EventView.t() | map()) :: t()
  def absorb(%__MODULE__{run: %{id: run_id}} = feed, %{run_id: run_id, seq: seq} = event)
      when is_integer(seq) do
    if seq <= feed.cursor do
      feed
    else
      drain(%{feed | pending: Map.put_new(feed.pending, seq, event)})
    end
  end

  def absorb(%__MODULE__{} = feed, _event), do: feed

  defp drain(%__MODULE__{} = feed) do
    case Map.pop(feed.pending, feed.cursor + 1) do
      {nil, _pending} -> feed
      {event, pending} -> drain(apply_event(%{feed | pending: pending, cursor: event.seq}, event))
    end
  end

  defp apply_event(feed, %{kind: :stage_started} = event) do
    payload = payload(event)

    stage = %Stage{
      id: Map.get(event, :stage_id),
      role: known_atom(field(payload, "role")),
      attempt: field(payload, "attempt"),
      status: :running
    }

    put_stage(%{feed | status: :running}, stage)
  end

  defp apply_event(feed, %{kind: :stage_finished} = event) do
    payload = payload(event)
    outcome = known_atom(field(payload, "outcome"))

    feed
    |> update_stage(Map.get(event, :stage_id), &%{&1 | status: :finished, outcome: outcome})
    |> put_cost(field(payload, "spent_usd"))
  end

  defp apply_event(feed, %{kind: :gate_opened} = event) do
    payload = payload(event)

    gate = %Gate{
      id: field(payload, "gate_id"),
      kind: known_atom(field(payload, "kind")),
      stage_id: Map.get(event, :stage_id),
      ask: nil
    }

    %{feed | gate: gate, status: :awaiting_input}
  end

  defp apply_event(%{gate: %Gate{} = gate} = feed, %{kind: :gate_decided} = event) do
    if field(payload(event), "gate_id") in [gate.id, nil],
      do: %{feed | gate: nil, status: :running, decided: [gate.kind | feed.decided]},
      else: feed
  end

  defp apply_event(feed, %{kind: :artifact_recorded} = event) do
    payload = payload(event)

    case field(payload, "artifact_id") do
      nil ->
        feed

      id ->
        type = known_atom(field(payload, "type"))
        entry = %{id: id, stage_id: Map.get(event, :stage_id)}
        %{feed | artifacts: Map.update(feed.artifacts, type, [entry], &append_new(&1, entry))}
    end
  end

  defp apply_event(feed, %{kind: :terminal} = event) do
    payload = payload(event)

    status =
      case known_atom(field(payload, "state")) do
        state when is_atom(state) and not is_nil(state) -> state
        _other -> feed.status
      end

    put_cost(%{feed | status: status, gate: nil, terminated?: true}, field(payload, "spent_usd"))
  end

  defp apply_event(feed, _event), do: feed

  defp append_new(entries, %{id: id} = entry) do
    if Enum.any?(entries, &(&1.id == id)), do: entries, else: entries ++ [entry]
  end

  defp put_stage(feed, %Stage{id: id} = stage) do
    case Map.fetch(feed.stage_index, id) do
      {:ok, at} ->
        %{feed | stages: List.replace_at(feed.stages, at, stage)}

      :error ->
        %{
          feed
          | stages: feed.stages ++ [stage],
            stage_index: Map.put(feed.stage_index, id, length(feed.stages))
        }
    end
  end

  defp update_stage(feed, id, fun) do
    case Map.fetch(feed.stage_index, id) do
      {:ok, at} -> %{feed | stages: List.update_at(feed.stages, at, fun)}
      :error -> put_stage(feed, fun.(%Stage{id: id, status: :running}))
    end
  end

  defp put_cost(feed, nil), do: feed

  defp put_cost(feed, spent) do
    case decimal(spent) do
      nil -> feed
      cost -> %{feed | cost: cost}
    end
  end

  defp decimal(%Decimal{} = value), do: value
  defp decimal(value) when is_integer(value), do: Decimal.new(value)
  defp decimal(value) when is_float(value), do: Decimal.from_float(value)

  defp decimal(value) when is_binary(value) do
    case Decimal.parse(value) do
      {decimal, ""} -> decimal
      _other -> nil
    end
  end

  defp decimal(_value), do: nil

  defp payload(%{payload: payload}) when is_map(payload), do: payload
  defp payload(_event), do: %{}

  @doc false
  @spec field(map(), String.t()) :: term()
  def field(payload, key) when is_map(payload) do
    case Map.fetch(payload, key) do
      {:ok, value} -> value
      :error -> Map.get(payload, String.to_existing_atom(key))
    end
  rescue
    ArgumentError -> nil
  end

  defp known_atom(value) when is_atom(value), do: value

  defp known_atom(value) when is_binary(value) do
    String.to_existing_atom(value)
  rescue
    ArgumentError -> value
  end

  defp known_atom(value), do: value
end
