defmodule Lagrange.Loop.GateWait do
  @moduledoc """
  A gate's wait for a check seat (`coding-loop/FR-12302`): reads it from the
  output of `lagrange-mix` as it comes, and from the `seat_wait` and
  `seat_taken` events the runner records of it.
  """
  @moduledoc tier: :internal

  import Ash.Expr, only: [expr: 1]
  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Loop}

  # The longest one wait lasts: `LAGRANGE_MIX_MAX_WAIT_S` of `lagrange-mix`.
  @longest_s 7200
  @waits ~r/^lagrange-mix: (.+); this run waits for the first free seat$/
  @queued ~r/^lagrange-lane-gate: run \S+ of \S+ queued (\d+)/
  @refused ~r/^lagrange-lane-gate: (.+)$/
  @seat ~r/^lane-gate: seat (\d+) of /
  @here ~r/^lagrange-mix: (?:build:fallback:|.*\(host=local\)$)/
  @ends ~w(seat_wait seat_taken gate_run)

  defstruct [:say, :since, :reason, :place, rest: "", done: false]

  @doc """
  The `:into` of a gate's command: its whole output, with `say` called with
  `"seat_wait"` and `"seat_taken"` and their data as the lines come; `""`
  without `say`.
  """
  def into(nil), do: ""
  def into(say) when is_function(say, 2), do: %__MODULE__{say: say}

  @doc false
  def read(%{done: true} = wait, _data), do: wait

  def read(wait, data) do
    {lines, [rest]} = (wait.rest <> data) |> String.split("\n") |> Enum.split(-1)
    Enum.reduce(lines, %{wait | rest: rest}, &line/2)
  end

  @doc false
  def finish(wait), do: taken(wait, nil)

  defp line(_line, %{done: true} = wait), do: wait

  defp line(line, wait) do
    cond do
      match = Regex.run(@seat, line) -> taken(wait, List.last(match))
      line =~ @here -> taken(wait, "local")
      match = Regex.run(@queued, line) -> %{wait | place: String.to_integer(List.last(match))}
      match = Regex.run(@refused, line) -> %{wait | reason: reason(List.last(match))}
      match = wait.since == nil && Regex.run(@waits, line) -> begun(wait, List.last(match))
      true -> wait
    end
  end

  # The gate names a run by its whole encoded call, which says nothing to a reader.
  defp reason(text), do: String.replace(text, ~r/\bmix:\S+?(?=;|\s|$)/, "mix")

  defp begun(wait, why) do
    wait = %{wait | since: System.monotonic_time(:second), reason: wait.reason || why}
    wait.say.("seat_wait", %{"reason" => wait.reason, "place" => wait.place})
    wait
  end

  defp taken(%{since: nil} = wait, _seat), do: %{wait | done: true}
  defp taken(%{done: true} = wait, _seat), do: wait

  defp taken(wait, seat) do
    seconds = System.monotonic_time(:second) - wait.since
    wait.say.("seat_taken", %{"seconds" => seconds, "reason" => wait.reason, "seat" => seat})
    %{wait | done: true}
  end

  @doc "The open `seat_wait` event of each live loop that waits for a seat at `now`, by loop id."
  @spec open(DateTime.t()) :: %{String.t() => struct()}
  def open(now) do
    live = Loop |> Ash.Query.filter(is_nil(outcome)) |> Ash.Query.select([:id]) |> Ash.read!()
    from = DateTime.add(now, -@longest_s)

    newest =
      Event
      |> Ash.Query.filter(loop_id in ^Enum.map(live, & &1.id) and kind in @ends)
      |> Ash.Query.filter(inserted_at >= ^from)
      |> Ash.Query.distinct(:loop_id)
      |> Ash.Query.distinct_sort(seq: :desc)
      |> Ash.read!()

    for %{kind: "seat_wait"} = wait <- newest, into: %{}, do: {wait.loop_id, wait}
  end

  @doc "How `wait` reads at `now`: its age, its place when it began and the refusal."
  @spec said(struct(), DateTime.t()) :: String.t()
  def said(%{data: data} = wait, now) do
    place = if data["place"], do: ", queued #{data["place"]} when it began", else: ""

    "waits for a check seat for #{div(max(DateTime.diff(now, wait.inserted_at), 0), 60)} min" <>
      "#{place}: #{data["reason"]}"
  end

  @doc "The seconds the gates of the loop `id` waited for a seat between `from` and `to`."
  @spec seconds(String.t(), DateTime.t(), DateTime.t()) :: non_neg_integer()
  def seconds(id, from, to) do
    waited =
      expr(
        fragment(
          """
          extract(epoch from least(
            (select min(e.inserted_at) from events e where e.loop_id = ? and e.seq > ? and e.kind = any(?)),
            ? + make_interval(secs => ?), ?) - greatest(?, ?))::float
          """,
          loop_id,
          seq,
          ^@ends,
          inserted_at,
          ^(@longest_s * 1.0),
          ^to,
          inserted_at,
          ^from
        )
      )

    Event
    |> Ash.Query.filter(loop_id == ^id and kind == "seat_wait")
    |> Ash.aggregate!(
      {:seconds, :sum, expr: expr(fragment("greatest(?, 0)", ^waited)), expr_type: :float}
    )
    |> then(&round(&1.seconds || 0))
  end

  defimpl Collectable do
    alias Lagrange.Loop.GateWait

    def into(wait) do
      {{wait, []},
       fn
         {wait, out}, {:cont, data} ->
           {GateWait.read(wait, data), [out | data]}

         {wait, out}, :done ->
           GateWait.finish(wait)
           IO.iodata_to_binary(out)

         _acc, :halt ->
           :ok
       end}
    end
  end
end
