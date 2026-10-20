if Mix.env() == :test do
  defmodule Axonn.Engine.Port.Conformance.FakeDriver do
    @moduledoc """
    Drives `Axonn.Engine.Port.Fake` for the conformance suite (007 T028).

    The scope it hands the suite is a placeholder: the fake ignores scopes, and
    the suite's checks are about ordering and isolation between *runs*, which do
    not need one. Tenant isolation is checked against the live adapter alone, and
    `Axonn.Engine.Port.LiveConformanceTest` says so where the check would
    otherwise appear to be missing.
    """
    @behaviour Axonn.Engine.Port.Conformance.Driver

    alias Axonn.Engine.Port.Fake

    @impl true
    def setup_conformance do
      _ = start(Fake)
      %{scope: :fake_scope, thread_id: Ash.UUID.generate()}
    end

    defp start(fake) do
      case fake.start_link([]) do
        {:ok, _pid} -> :ok
        {:error, {:already_started, _pid}} -> fake.reset()
      end
    end

    @impl true
    def emit(run_id, kind, payload, opts) do
      case Fake.emit(run_id, kind, payload, opts) do
        {:ok, event} -> {:ok, event.seq}
        other -> other
      end
    end

    @impl true
    def replay(run_id, seq), do: Fake.replay(run_id, seq)

    @impl true
    def terminate(run_id, cause) do
      case Fake.terminate(run_id, :failed, cause) do
        {:ok, _view} -> :ok
        other -> other
      end
    end

    @impl true
    def open_gate(run_id, awaited) do
      case Fake.open_gate(run_id, awaited) do
        {:ok, _event} -> :ok
        other -> other
      end
    end

    @impl true
    def expire_gate(run_id), do: Fake.expire_gate(run_id)
  end
end
