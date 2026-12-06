defmodule Lagrange.Loop.TickSampler do
  @moduledoc """
  Samples a process's stack while a watch tick runs and names the functions
  it spent its time in, so the tick line points at its slow work
  (`coding-loop/FR-418`).
  """

  @own ["Elixir.Lagrange.", "Elixir.Gatehouse."]

  @spec start(pid(), pos_integer()) :: pid()
  def start(pid, every_ms \\ 100) do
    old = :erlang.system_flag(:backtrace_depth, 40)
    if old > 40, do: :erlang.system_flag(:backtrace_depth, old)
    spawn_link(fn -> sample(pid, every_ms, take(pid, %{}), 1) end)
  end

  @doc "Stops the sampler; the `top` callees of the tick most sampled, with their share in percent."
  @spec stop(pid(), pos_integer()) :: [{String.t(), non_neg_integer()}]
  def stop(sampler, top \\ 5) do
    ref = make_ref()
    send(sampler, {:stop, self(), ref})

    receive do
      {^ref, counts, total} -> shares(counts, total, top)
    after
      5_000 -> []
    end
  end

  @doc false
  @spec shares(%{String.t() => pos_integer()}, non_neg_integer(), pos_integer()) ::
          [{String.t(), non_neg_integer()}]
  def shares(counts, total, top) do
    counts
    |> Enum.group_by(fn {name, _} -> name |> String.split(">") |> hd() end, &elem(&1, 1))
    |> Enum.map(fn {callee, ns} -> {callee, Enum.sum(ns)} end)
    |> Enum.sort_by(&(-elem(&1, 1)))
    |> Enum.take(top)
    |> Enum.map(fn {callee, n} -> {callee, div(n * 100, max(total, 1))} end)
  end

  defp sample(pid, every_ms, counts, total) do
    receive do
      {:stop, from, ref} -> send(from, {ref, counts, total})
    after
      every_ms -> sample(pid, every_ms, take(pid, counts), total + 1)
    end
  end

  defp take(pid, counts) do
    case frame(pid) do
      nil -> counts
      name -> Map.update(counts, name, 1, &(&1 + 1))
    end
  end

  defp frame(pid) do
    case Process.info(pid, :current_stacktrace) do
      {:current_stacktrace, stack} -> name(stack)
      nil -> nil
    end
  end

  @doc false
  @spec name([tuple()]) :: String.t() | nil
  def name(stack) do
    own = for {m, f, a, _} <- stack, own?(m), do: {m, "#{inspect(m)}.#{f}/#{a}"}
    {inner, outer} = Enum.split_while(own, fn {m, _} -> m != Lagrange.Loop.Watch end)

    case {inner, outer} do
      {[], [{_, watch} | _]} -> watch
      {[], []} -> nil
      {[{_, only}], _} -> only
      {[{_, innermost} | _], _} -> "#{elem(List.last(inner), 1)}>#{innermost}"
    end
  end

  defp own?(module) do
    name = Atom.to_string(module)
    module != __MODULE__ and Enum.any?(@own, &String.starts_with?(name, &1))
  end
end
