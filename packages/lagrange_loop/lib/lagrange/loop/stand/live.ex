defmodule Lagrange.Loop.Stand.Live do
  @moduledoc """
  The coder of a live stand run (`coding-loop/FR-2190`): the agent
  `:adapter` of its options, each call priced by the turn's model from
  `:prices` (USD per million tokens of `input`, `output`, `cache_read` and
  `cache_write_1h`, keyed by a substring of the model id, the longest
  winning), else by its `Lagrange.Models` row at the call's context, and
  added to `:spend`. The call that takes the spend past
  `:budget`, or a call of a model with no price, halts the session; every
  later turn is refused before an agent starts. One `:spend` serves every
  scenario of a run, so the budget is the run's.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Loop.Agent

  @doc "A spend counter for one live run."
  def spend do
    {:ok, pid} = Elixir.Agent.start_link(fn -> %{usd: 0.0, calls: %{}, halted: nil} end)
    pid
  end

  @doc "The run's spend in USD and why it halted (`:budget`, `:unpriced`, or nil)."
  def spent(spend), do: Elixir.Agent.get(spend, &{Float.round(&1.usd, 4), &1.halted})

  @doc """
  Why a live run may not start, or nil: `budget` missing or not positive, a
  model of `models` with no price in `prices`, or `config_dir` one of `loop_dirs`.
  """
  def refusal(budget, models, prices, config_dir, loop_dirs) do
    unpriced = Enum.reject(models, &price(prices, &1))

    cond do
      not (is_number(budget) and budget > 0) ->
        "a live run needs --budget USD, a positive figure"

      unpriced != [] ->
        "no price for #{Enum.join(unpriced, ", ")} in loop: [budget: [prices:]]"

      config_dir && Path.expand(config_dir) in Enum.map(loop_dirs, &Path.expand/1) ->
        "CLAUDE_CONFIG_DIR #{config_dir} is a loop account; a live run uses another sign-in"

      true ->
        nil
    end
  end

  @doc """
  The price set of `model`: the entry of the longest key of `prices` it
  contains, else `{:row, row}` of its model table row, else nil.
  """
  def price(prices, model) do
    prices
    |> Enum.filter(fn {key, _p} -> String.contains?(model, to_string(key)) end)
    |> Enum.max_by(fn {key, _p} -> String.length(to_string(key)) end, fn -> nil end)
    |> case do
      {_key, p} ->
        Map.new(p)

      nil ->
        case Lagrange.Models.row(model) do
          :unknown -> nil
          row -> {:row, row}
        end
    end
  end

  @impl true
  def auth_status(opts) do
    adapter = Keyword.fetch!(opts, :adapter)

    if function_exported?(adapter, :auth_status, 1),
      do: adapter.auth_status(adapter_opts(opts)),
      else: :unknown
  end

  @impl true
  def turn(request, opts) do
    spend = Keyword.fetch!(opts, :spend)

    case spent(spend) do
      {_usd, nil} ->
        p = price(Keyword.fetch!(opts, :prices), request.model[:model] || "")
        on_call = charged(request.on_call, spend, p, Keyword.fetch!(opts, :budget))

        Keyword.fetch!(opts, :adapter).turn(%{request | on_call: on_call}, adapter_opts(opts))

      {usd, why} ->
        {:error, {:agent_exit, 0, "stand #{why}: spent #{usd} USD"}}
    end
  end

  defp adapter_opts(opts), do: Keyword.drop(opts, [:adapter, :spend, :prices, :budget])

  defp charged(on_call, spend, price, budget) do
    fn context, call ->
      case charge(spend, price, budget, call) do
        :cont -> on_call.(context, call)
        :halt -> :halt
      end
    end
  end

  # A call's events repeat its key as its output grows, so each event adds
  # the call's price less what its earlier events added.
  defp charge(spend, price, budget, call) do
    Elixir.Agent.get_and_update(spend, fn s ->
      cond do
        s.halted ->
          {:halt, s}

        price == nil ->
          {:halt, %{s | halted: :unpriced}}

        true ->
          usd = cost(price, call)

          s = %{
            s
            | usd: s.usd + usd - Map.get(s.calls, call.key, 0.0),
              calls: Map.put(s.calls, call.key, usd)
          }

          if s.usd >= budget, do: {:halt, %{s | halted: :budget}}, else: {:cont, s}
      end
    end)
  end

  defp cost({:row, row}, call),
    do:
      cost(Lagrange.Models.prices(row, call.input + call.cache_read + call.cache_creation), call)

  defp cost(p, call) do
    (call.input * rate(p, :input) + call.output * rate(p, :output) +
       call.cache_read * rate(p, :cache_read) + call.cache_creation * rate(p, :cache_write_1h)) /
      1_000_000
  end

  defp rate(p, name), do: Map.get(p, name) || Map.get(p, Atom.to_string(name)) || 0
end
