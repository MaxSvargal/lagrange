defmodule Lagrange.Hosting.Beam.Admission do
  @moduledoc """
  Admits a gateway on its own conformance run (`sandbox/FR-280`, design D3).
  A remote gateway's launcher probes the capability groups a BEAM sandbox
  needs, over the SSH link its sandboxes launch through; the platform's own
  host is probed in place. A failed group keeps the gateway out of placement
  and is named in the refusal.
  """

  require Logger

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.Beam.Remote
  alias Lagrange.Hosting.Workers.AwaitCapacity

  @callback failed_groups(Gateway.t()) :: {:ok, [String.t()]} | {:error, term()}

  @type refusal :: {:conformance_failed, [String.t()]} | {:probe_failed, term()}

  @doc "Registers a gateway reached at `attrs.launch_target` and admits it."
  @spec register(map()) :: {:ok, Gateway.t()} | {:error, refusal() | term()}
  def register(attrs) do
    with {:ok, gateway} <-
           Gateway
           |> Ash.Changeset.for_create(:register, Map.put(attrs, :hardening_available, false),
             authorize?: false
           )
           |> Ash.create() do
      admit(gateway)
    end
  end

  @doc "Runs the gateway's conformance and admits it when no group failed."
  @spec admit(Gateway.t()) :: {:ok, Gateway.t()} | {:error, refusal() | term()}
  def admit(%Gateway{} = gateway) do
    case conformance().failed_groups(gateway) do
      {:ok, []} -> pass(gateway)
      {:ok, failed} -> refuse(gateway, :hardening_absent, {:conformance_failed, failed})
      {:error, reason} -> refuse(gateway, :probe_failed, {:probe_failed, reason})
    end
  end

  @doc false
  @spec failed_groups(Gateway.t()) :: {:ok, [String.t()]} | {:error, term()}
  def failed_groups(%Gateway{launch_target: nil}) do
    {:ok,
     ExSandbox.Mechanism.Beam.required_capabilities()
     |> ExSandbox.Capability.missing()
     |> Enum.map(&to_string(&1.name))}
  end

  def failed_groups(%Gateway{launch_target: target}) do
    with {:ok, output} <- Remote.run(target, ["conform"]) do
      {:ok, String.split(output, "\n", trim: true)}
    end
  end

  defp pass(gateway) do
    with {:ok, gateway} <- record(gateway, true),
         {:ok, gateway} <-
           gateway
           |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
           |> Ash.update() do
      Links.open(gateway)
      AwaitCapacity.wake()
      {:ok, gateway}
    end
  end

  defp refuse(gateway, reason, refusal) do
    Logger.error("hosting: gateway #{gateway.node_name} not admitted: #{inspect(refusal)}")

    with {:ok, gateway} <- record(gateway, false),
         {:ok, _gateway} <- take_out(gateway, reason) do
      {:error, refusal}
    end
  end

  @doc "Marks `gateway` unavailable for `reason`."
  @spec take_out(Gateway.t(), atom()) :: {:ok, Gateway.t()} | {:error, term()}
  def take_out(gateway, reason) do
    gateway
    |> Ash.Changeset.for_update(:mark_unavailable, %{reason: reason}, authorize?: false)
    |> Ash.update()
  end

  defp record(gateway, hardening_available) do
    gateway
    |> Ash.Changeset.for_update(
      :record_conformance,
      %{hardening_available: hardening_available},
      authorize?: false
    )
    |> Ash.update()
  end

  defp conformance do
    Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
    |> Keyword.get(:conformance, __MODULE__)
  end
end
