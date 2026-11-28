defmodule Lagrange.Hosting.Changes.DeriveAvailability do
  @moduledoc """
  Computes an environment's `availability_mode` from its purpose and its
  account's plan.

  The rule is one sentence: **development and staging sandboxes stop when idle;
  a production sandbox stops when idle only on a free account, and never on a
  paid one** (`Lagrange.Tenancy.Plans.paid?/1`, `tenancy/FR-012`). As a table:

  | purpose | plan | `availability_mode` |
  | --- | --- | --- |
  | `:production` | any but `:free` | `:always_running` |
  | `:production` | `:free` | `:on_demand` |
  | `:development` | either | `:on_demand` |
  | `:staging` | either | `:on_demand` |

  The template takes this module through its `availability_derivation:` option.

  ⚠️ It writes `idle_timeout_seconds` as well as the mode, during changeset
  construction: the template validates the pair both ways, before any hook runs.
  Going to `:always_running` clears the timeout; coming back to `:on_demand` fills
  the platform default only when the row has none.

  A tenant `owner_ref` does not resolve to gets `:free`.
  """
  use Ash.Resource.Change

  alias Ash.Changeset
  alias Lagrange.Tenancy.Tenant

  @impl true
  def change(changeset, _opts, _context) do
    purpose = Changeset.get_attribute(changeset, :purpose) || :development

    apply_mode(changeset, mode(purpose, plan(changeset)))
  end

  defp mode(:production, plan) do
    if Lagrange.Tenancy.Plans.paid?(plan), do: :always_running, else: :on_demand
  end

  defp mode(_purpose, _plan), do: :on_demand

  defp apply_mode(changeset, :always_running) do
    changeset
    |> Changeset.force_change_attribute(:availability_mode, :always_running)
    |> Changeset.force_change_attribute(:idle_timeout_seconds, nil)
    |> start_when_kept_up()
  end

  defp apply_mode(changeset, :on_demand) do
    timeout =
      Changeset.get_attribute(changeset, :idle_timeout_seconds) ||
        Lagrange.Hosting.default_idle_timeout_seconds()

    changeset
    |> Changeset.force_change_attribute(:availability_mode, :on_demand)
    |> Changeset.force_change_attribute(:idle_timeout_seconds, timeout)
  end

  # ⚠️ On create `owner_ref` is not on the row yet: the library copies it from
  # the project in a `before_action` hook that runs after this change. So a
  # create resolves it through the changeset's `project_id`, as the library will.
  defp plan(changeset) do
    changeset
    |> owner_ref()
    |> tenant_plan()
  end

  defp owner_ref(changeset) do
    case Changeset.get_attribute(changeset, :owner_ref) do
      nil -> owner_ref_via_project(changeset)
      owner_ref -> owner_ref
    end
  end

  defp owner_ref_via_project(changeset) do
    project_resource =
      changeset.resource
      |> Ash.Resource.Info.relationship(:project)
      |> Map.fetch!(:destination)

    with project_id when not is_nil(project_id) <-
           Changeset.get_attribute(changeset, :project_id),
         {:ok, project} <- Ash.get(project_resource, project_id, authorize?: false) do
      project.owner_ref
    else
      _ -> nil
    end
  end

  # ⚠️ An environment the idle sweep stopped while `:on_demand` stays stopped
  # when it becomes `:always_running`: the sweep no longer touches it and the
  # request path does not wake it. The switch owes the start.
  defp start_when_kept_up(%Changeset{action_type: :update, data: data} = changeset)
       when data.availability_mode != :always_running do
    Changeset.after_action(changeset, fn _changeset, environment ->
      with {:ok, %{state: :stopped}} <-
             Lagrange.Hosting.Interface.sandbox_for_environment(environment.id) do
        Lagrange.Hosting.Workers.ColdStartWorker.request(environment.id, priority: 2)
      end

      {:ok, environment}
    end)
  end

  defp start_when_kept_up(changeset), do: changeset

  defp tenant_plan(nil), do: :free

  defp tenant_plan(owner_ref) do
    case Ash.get(Tenant, owner_ref, authorize?: false) do
      {:ok, %Tenant{plan: plan}} -> plan
      _ -> :free
    end
  end
end
