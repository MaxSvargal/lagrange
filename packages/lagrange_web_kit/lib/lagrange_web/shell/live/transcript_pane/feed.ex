defmodule LagrangeWeb.Shell.Live.TranscriptPane.Feed do
  @moduledoc """
  The tracked run's events as the transcript draws them, held so that
  absorbing one costs the same at the run's 3,000th event as at its first.
  The run's state (gate, stage role, briefing, end) is `@feed`, the
  `Lagrange.Engine.Feed` `LagrangeWeb.Shell.Live.RunFeed` keeps.

  `to_list/1` is O(n): use it only on paths already proportional to the run,
  such as a reload or a person's action.
  """
  @moduledoc tier: :internal

  defstruct rev: [], count: 0, last_seq: nil

  @type t :: %__MODULE__{rev: [map()], count: non_neg_integer(), last_seq: integer() | nil}

  @doc "An empty feed."
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc "The feed holding `events`, which are in sequence order."
  @spec new([map()]) :: t()
  def new(events) when is_list(events), do: push(new(), events)

  @doc """
  Appends the delivered events, in sequence order, in time proportional to
  the delivered events alone.
  """
  @spec push(t(), [map()]) :: t()
  def push(%__MODULE__{} = feed, delivered) when is_list(delivered),
    do: Enum.reduce(delivered, feed, &push_one/2)

  defp push_one(event, feed) do
    %{
      feed
      | rev: [event | feed.rev],
        count: feed.count + 1,
        last_seq: newer(feed.last_seq, Map.get(event, :seq))
    }
  end

  defp newer(nil, seq), do: seq
  defp newer(held, nil), do: held
  defp newer(held, seq), do: max(held, seq)

  @doc "The events, oldest first. O(n): never on a per-event path."
  @spec to_list(t()) :: [map()]
  def to_list(%__MODULE__{rev: rev}), do: Enum.reverse(rev)

  @doc "How many events the feed holds."
  @spec count(t()) :: non_neg_integer()
  def count(%__MODULE__{count: count}), do: count

  @doc "The largest `seq` held, or `nil` for an empty feed."
  @spec last_seq(t()) :: integer() | nil
  def last_seq(%__MODULE__{last_seq: seq}), do: seq
end
