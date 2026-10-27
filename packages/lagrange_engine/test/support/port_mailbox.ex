defmodule Lagrange.Engine.Test.PortMailbox do
  @moduledoc "Drains the test mailbox through an `Lagrange.Engine.Port.AgentRuns` subscription."

  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Port.Subscription

  @doc "Every message goes through `AgentRuns.absorb/2`, so a delivery for another run is ignored, not let through."
  @spec drain(Subscription.t(), non_neg_integer()) :: {Subscription.t(), [struct()]}
  def drain(subscription, timeout \\ 150), do: do_drain(subscription, [], timeout)

  defp do_drain(subscription, acc, timeout) do
    receive do
      message ->
        case AgentRuns.absorb(subscription, message) do
          {:ok, subscription, events} -> do_drain(subscription, acc ++ events, timeout)
          :ignore -> do_drain(subscription, acc, timeout)
        end
    after
      timeout -> {subscription, acc}
    end
  end
end
