defmodule Lagrange.Hosting.StatusWatcher.Cadence do
  @moduledoc """
  How often a watched environment is re-read, as a function of the state it is
  in.

  | class        | states                                                  | re-read              |
  |:-------------|:--------------------------------------------------------|:---------------------|
  | transitional | `:starting`, `:stopping`, `:waiting_for_capacity`        | `transitional_ms/0`  |
  | settled      | `:running`, `:stopped`, `:provisioned`, `:absent`, `:unknown` | `settled_ms/0`  |

  `:unknown` is settled: it is what a struggling mechanism returns, and
  re-reading it aggressively hammers that mechanism.

  ⚠️ This is the one place to change these numbers. A transition the platform did
  not cause is invisible for up to `settled_ms`; the platform's own acts call
  `invalidate/1` instead of waiting for a tick.

  Each number is overridable:

      config :lagrange_hosting, Lagrange.Hosting.StatusWatcher.Cadence,
        settled_ms: 30_000
  """

  @transitional_ms 1_000
  @settled_ms 15_000
  @grace_ms 500

  @transitional_states [:starting, :stopping, :waiting_for_capacity]

  @doc "The re-read interval for an environment reporting `state`."
  @spec interval_ms(atom()) :: pos_integer()
  def interval_ms(state) when state in @transitional_states, do: transitional_ms()
  def interval_ms(_settled), do: settled_ms()

  @doc "How long a transitional environment waits before it is re-read."
  @spec transitional_ms() :: pos_integer()
  def transitional_ms, do: configured(:transitional_ms, @transitional_ms)

  @doc "How long a settled environment waits before it is re-read."
  @spec settled_ms() :: pos_integer()
  def settled_ms, do: configured(:settled_ms, @settled_ms)

  @doc """
  How long past its interval a read may run before it is disclosed as overdue.

  Shares the product's preview panel's grace threshold and its
  disconnected-banner delay: the interval below which a person reads a
  flicker as noise rather than as news.
  """
  @spec grace_ms() :: pos_integer()
  def grace_ms, do: configured(:grace_ms, @grace_ms)

  @doc "Whether `state` is re-read on the transitional interval."
  @spec transitional?(atom()) :: boolean()
  def transitional?(state), do: state in @transitional_states

  defp configured(key, default) do
    :lagrange_hosting
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(key, default)
  end
end
