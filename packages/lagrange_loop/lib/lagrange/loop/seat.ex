defmodule Lagrange.Loop.Seat do
  @moduledoc """
  A seat's target of running loops (`coding-loop/FR-561`): the profile's
  `lanes` while the load is under the bound, one less per tick while it is
  over, down to `lanes_min`, and one more per tick after 10 minutes under it.
  Each watch tick of a seat with `lanes` records one `seat_tick` event, which
  carries the target to the next tick.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.LoadAdmission
  alias Lagrange.Loop.Store.Event

  @calm_s 600
  @kind "seat_tick"
  @per_core 2.0

  @type settings :: %{
          name: String.t(),
          lanes: pos_integer() | nil,
          lanes_min: pos_integer() | nil,
          per_core: number()
        }

  @doc "The kind of the event a watch tick records."
  @spec kind() :: String.t()
  def kind, do: @kind

  @doc """
  The seat of `profile` (or none) under the `loop:` settings `config`: its
  name, `lanes` (the profile's over the loop's, nil for none), `lanes_min`
  (default and at most `lanes`) and the load per core of its bound.
  """
  @spec settings(Lagrange.Loop.HostProfile.t() | nil, keyword()) :: settings()
  def settings(profile, config) do
    lanes = (profile && profile.lanes) || config[:lanes]

    %{
      name: (profile && profile.name) || hostname(),
      lanes: lanes,
      lanes_min: lanes && min((profile && profile.lanes_min) || lanes, lanes),
      per_core: (profile && profile.load_per_core) || config[:load_per_core] || @per_core
    }
  end

  @doc """
  Whether `reading` (as `Lagrange.Loop.HostProfile.reading/0` gives it) is over
  the bound `per_core` gives, net of steal (`coding-loop/FR-523`); an unread
  load is not.
  """
  @spec over?(number(), map()) :: boolean()
  def over?(_per_core, %{load: nil}), do: false

  def over?(per_core, reading),
    do: LoadAdmission.measure(per_core, Map.merge(%{proof: false}, reading)).over

  @doc """
  The target after `prev` (the last tick's record, `%{}` for none) at `now`:
  `%{"target", "calm_since"}`, with `over` whether the load is over the bound.
  """
  @spec next(map(), settings(), boolean(), DateTime.t()) :: map()
  def next(_prev, %{lanes: nil}, _over, _now), do: %{"target" => nil, "calm_since" => nil}

  def next(prev, %{lanes: lanes, lanes_min: floor}, over, now) do
    last = (prev["target"] || lanes) |> max(floor) |> min(lanes)

    if over do
      %{"target" => max(last - 1, floor), "calm_since" => nil}
    else
      since = since(prev["calm_since"]) || now
      calm = DateTime.diff(now, since) >= @calm_s

      %{
        "target" => if(calm, do: min(last + 1, lanes), else: last),
        "calm_since" => DateTime.to_iso8601(since)
      }
    end
  end

  @doc """
  This tick's target of the seat in `root`: `next/4` over the last record,
  with `"over"`; `reader` gives the host's reading, read only when the seat
  may narrow.
  """
  @spec target(Path.t(), settings(), DateTime.t(), (-> map())) :: map()
  def target(root, seat, now, reader) do
    over =
      is_integer(seat.lanes) and seat.lanes_min < seat.lanes and over?(seat.per_core, reader.())

    root |> last() |> next(seat, over, now) |> Map.put("over", over)
  end

  @doc "The data of the seat's last `seat_tick` in `root`, `%{}` for none."
  @spec last(Path.t()) :: map()
  def last(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == @kind)
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> case do
      [event] -> event.data
      [] -> %{}
    end
  end

  @doc "Records one tick of the seat in `root`."
  @spec record(Path.t(), map()) :: :ok
  def record(root, data) do
    Ash.create!(Event, %{repo_root: root, kind: @kind, data: data}, action: :record)
    :ok
  end

  defp since(nil), do: nil

  defp since(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  defp hostname do
    {:ok, name} = :inet.gethostname()
    to_string(name)
  end
end
