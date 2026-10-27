defmodule Lagrange.Engine.Port.Subscription do
  @moduledoc """
  The history/live join, and the state it needs to be correct.

  The bus offers no reliable replay and its reconnect replay duplicates, so the join
  between history to date and live events is the platform's to build. Three
  failures sit between the two, each invisible to a consumer that just forwards:

  | Hazard | What the consumer would see | Handled by |
  |---|---|---|
  | An event delivered live **and** present in history | the same plan twice | `seq <= last_seq` is dropped |
  | An event arriving **before** an earlier one | a stage finishing before it started | held in `pending` until the gap fills |
  | An event belonging to **another run** | another tenant's work | `run_id` mismatch is dropped |

  ⚠️ The buffer is why this is a struct, not a comparison: *drop anything not above
  the highest `seq` seen* turns an out-of-order pair into a **permanent gap**, since 4
  arriving after 5 looks like a duplicate, and a missing event leaves no trace.

  Both adapters delegate here: the join is a term of the contract, and each adapter
  only turns its own transport's message into an `EventView`.

  `pending` holds only events that arrived early, so it is empty in ordinary
  operation. `seq` is allocated and inserted in one transaction, so a permanent skip
  cannot happen; if it ever does, a growing `pending` is the loud symptom.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Port.EventView

  @enforce_keys [:adapter, :run_id, :ref]
  defstruct [:adapter, :run_id, :ref, last_seq: 0, pending: %{}]

  @type t :: %__MODULE__{
          adapter: module(),
          run_id: String.t(),
          ref: term(),
          last_seq: non_neg_integer(),
          pending: %{optional(pos_integer()) => EventView.t()}
        }

  @doc """
  Opens a subscription positioned after `last_seq`.

  `last_seq` is the last event the consumer has **already seen**, which is what
  makes a reconnect exact: it is the number it saw, not a guess at the next
  one.
  """
  @spec new(module(), String.t(), term(), non_neg_integer()) :: t()
  def new(adapter, run_id, ref, last_seq \\ 0)
      when is_atom(adapter) and is_binary(run_id) and is_integer(last_seq) and last_seq >= 0 do
    %__MODULE__{adapter: adapter, run_id: run_id, ref: ref, last_seq: last_seq}
  end

  @doc """
  Advances the subscription past a batch of already-ordered history.

  Used for the events read from durable storage at subscribe time. They are
  contiguous by construction, so they need no buffering -- but they do need to
  move `last_seq`, and they may need to *release* live events that arrived
  while the read was in flight.
  """
  @spec absorb_history(t(), [EventView.t()]) :: {t(), [EventView.t()]}
  def absorb_history(%__MODULE__{} = subscription, events) when is_list(events) do
    Enum.reduce(events, {subscription, []}, fn event, {subscription, seen} ->
      case absorb(subscription, event) do
        {:ok, subscription, released} -> {subscription, seen ++ released}
        :ignore -> {subscription, seen}
      end
    end)
  end

  @doc """
  Takes one event and returns whatever is now deliverable, in order.

  ⚠️ Two outcomes. `:ignore` means *this subscription is not keeping it*: a
  duplicate, or another run's event. `{:ok, subscription, []}` means *kept, and
  nothing is deliverable yet*: an early event, now buffered. Collapsing the
  second into the first would drop the buffer with the discarded subscription.
  """
  @spec absorb(t(), EventView.t()) :: {:ok, t(), [EventView.t()]} | :ignore
  def absorb(%__MODULE__{run_id: run_id}, %EventView{run_id: other})
      when run_id != other,
      do: :ignore

  def absorb(%__MODULE__{last_seq: last_seq}, %EventView{seq: seq})
      when seq <= last_seq,
      do: :ignore

  def absorb(%__MODULE__{} = subscription, %EventView{} = event) do
    pending = Map.put_new(subscription.pending, event.seq, event)
    {released, last_seq, pending} = drain(pending, subscription.last_seq, [])

    {:ok, %{subscription | last_seq: last_seq, pending: pending}, released}
  end

  defp drain(pending, last_seq, released) do
    case Map.pop(pending, last_seq + 1) do
      {nil, _pending} -> {Enum.reverse(released), last_seq, pending}
      {event, pending} -> drain(pending, last_seq + 1, [event | released])
    end
  end
end
