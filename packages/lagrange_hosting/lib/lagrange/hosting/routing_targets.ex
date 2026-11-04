defmodule Lagrange.Hosting.RoutingTargets do
  @moduledoc "Hosting's answers to `Lagrange.Hosting.Routing.Targets` (`platform/FR-012`)."
  @moduledoc tier: :public
  @behaviour Lagrange.Hosting.Routing.Targets

  require Ash.Query

  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord

  @impl true
  def owner_ref(environment_id) do
    case Ash.get(Environment, environment_id, load: [:project], authorize?: false) do
      {:ok, %{project: %{owner_ref: owner_ref}}} -> owner_ref
      _ -> nil
    end
  end

  @impl true
  def project(project_id), do: Ash.get(Project, project_id, authorize?: false)

  @impl true
  def purpose(environment_id) do
    with {:ok, %{purpose: purpose}} <- Ash.get(Environment, environment_id, authorize?: false) do
      {:ok, purpose}
    end
  end

  @impl true
  def upstreams(environment_ids) do
    refs = environment_ids |> Enum.map(&to_string/1) |> Enum.uniq()
    routed = refs -- replacing_in_place(refs)

    SandboxRecord
    |> Ash.Query.filter(environment_ref in ^routed and state == :running and not is_nil(address))
    |> Ash.read!(authorize?: false)
    |> Map.new(&{&1.environment_ref, &1.address})
  end

  # ⚠️ The previous compute is already destroyed, so withholding answers with
  # the cold-start page rather than an unproven build (`routing/FR-033/S2`).
  defp replacing_in_place([]), do: []

  defp replacing_in_place(refs) do
    Deployment
    |> Ash.Query.for_read(:replacing_in_place, %{environment_refs: refs})
    |> Ash.read!(authorize?: false)
    |> Enum.map(&to_string(&1.environment_ref))
  end
end
