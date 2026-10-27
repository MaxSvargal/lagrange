if Mix.env() == :test do
  defmodule Lagrange.Engine.Port.Conformance.Helpers do
    @moduledoc """
    Mailbox and assertion helpers shared by the conformance checks.

    Everything here is transport-agnostic on purpose: a helper that knew the live
    adapter's message shape would be the live adapter's transport leaking
    into a suite that both adapters have to pass.
    """
    @moduledoc tier: :internal

    alias Lagrange.Engine.Port.AgentRuns
    alias Lagrange.Engine.Port.Subscription

    @doc false
    @spec drain(Subscription.t(), non_neg_integer()) :: {Subscription.t(), [struct()]}
    def drain(subscription, timeout \\ 150) do
      do_drain(subscription, [], timeout)
    end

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

    @doc false
    @spec flush() :: :ok
    def flush do
      receive do
        _message -> flush()
      after
        0 -> :ok
      end
    end

    @doc false
    @spec open_gate(module(), String.t(), map()) :: :ok | {:error, term()}
    def open_gate(driver, run_id, awaited), do: driver.open_gate(run_id, awaited)

    @doc false
    @spec expire_gate(module(), String.t()) :: :ok | {:error, term()}
    def expire_gate(driver, run_id), do: driver.expire_gate(run_id)

    @doc false
    @spec admitted_seq(String.t(), keyword()) :: non_neg_integer()
    def admitted_seq(run_id, scope) do
      {:ok, subscription, history} = AgentRuns.subscribe(run_id, scope: scope)
      :ok = AgentRuns.unsubscribe(subscription)
      flush()
      length(history)
    end

    @doc false
    @spec contiguous_from_one?([struct()]) :: boolean()
    def contiguous_from_one?(events) do
      seqs = Enum.map(events, & &1.seq)
      seqs == Enum.to_list(1..length(seqs)//1)
    end
  end
end
