defmodule Lagrange.Loop.Follow do
  @moduledoc """
  `mix lagrange.loop follow CHANGE` (`coding-loop/FR-1986`): prints each
  event of the change's newest loop as it is written and answers the exit
  code of its end.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Log
  alias Lagrange.Loop.Store.{Event, Loop}

  @poll 2_000

  @doc """
  Follows `change` of `root`; returns 0 landed or converged, 10 waiting on a
  person, 1 failed, stalled or stopped, 2 refused, 3 with no loop, 124 past
  `:timeout` seconds. `:print` and `:sleep` are seams.
  """
  @spec follow(Path.t(), String.t(), keyword()) :: non_neg_integer()
  def follow(root, change, opts \\ []) do
    print = Keyword.get(opts, :print, fn line -> Mix.shell().info(line) end)
    sleep = Keyword.get(opts, :sleep, &Process.sleep/1)
    deadline = opts[:timeout] && System.monotonic_time(:second) + opts[:timeout]
    step(root, change, %{print: print, sleep: sleep, deadline: deadline, seq: -1, loop: nil})
  end

  defp step(root, change, s) do
    case newest(root, change) do
      nil ->
        s.print.("no loop of #{change}")
        3

      loop ->
        s = if s.loop != loop.id, do: %{s | loop: loop.id, seq: -1}, else: s
        events = Event |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id}) |> Ash.read!()
        fresh = Enum.filter(events, &(&1.seq > s.seq))
        Enum.each(fresh, &s.print.(Log.line(&1)))
        s = if fresh == [], do: s, else: %{s | seq: List.last(fresh).seq}

        cond do
          loop.outcome not in [nil, :running] ->
            s.print.("loop #{String.slice(loop.id, 0, 8)} of #{change} ended #{loop.outcome}")
            code(loop.outcome)

          s.deadline && System.monotonic_time(:second) >= s.deadline ->
            s.print.("follow of #{change} timed out")
            124

          true ->
            s.sleep.(@poll)
            step(root, change, s)
        end
    end
  end

  defp newest(root, change) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(^change in changes)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> List.first()
  end

  defp code(:converged), do: 0
  defp code(:waiting), do: 10
  defp code(:refused), do: 2
  defp code(_outcome), do: 1
end
