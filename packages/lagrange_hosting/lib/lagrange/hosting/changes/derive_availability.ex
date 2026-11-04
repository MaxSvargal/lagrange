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

  ## It lives in `lagrange_hosting`, not in `ash_sandbox`

  `AshSandbox.EnvironmentTemplate` carries `purpose` and `availability_mode`,
  general facts about environments. The plans are this platform's
  commercial arrangement, so the template takes this module by name through
  its `availability_derivation:` option.

  ## ⚠️ It writes the timeout as well as the mode, and it must

  The template validates the pair both ways: `:on_demand` needs an
  `idle_timeout_seconds` and `:always_running` must not carry one. Writing only
  the mode would get every create *refused*.

  For the same reason this writes during changeset construction rather than
  from a `before_action` hook: `Ash.Changeset.for_action/4` runs an action's
  changes and *then* its validations, so a hook's writes land after the
  validation that was supposed to read them.

  ## ⚠️ The timeout is preserved on the way down, and defaulted only when absent

  Going to `:always_running` clears the timeout, because the row may not keep
  one. Coming back to `:on_demand` — a downgrade, most often — the row has
  none to keep, so the platform default fills in. An operator's own choice of
  timeout survives every re-derivation that leaves the mode `:on_demand`,
  which is what makes *"the idle timeout stays the operator's choice"* true.

  ## An account this cannot find is a free account

  `owner_ref` is a tenant id, and a tenant row it does not resolve to gets
  `:free`. That is the same reasoning as the attribute's default: there is no
  unclassified state, and the value that is cheapest to be wrong about is the
  one an unknown resolves to.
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
      # A missing or unresolvable project is not this change's error to
      # report: the library raises it against `:project_id`, where a caller
      # can act on it. Answering `nil` here means "no account", which resolves
      # to the free plan, and the create is refused a moment later anyway.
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
    # `authorize?: false`: this reads one column of the account that already
    # owns the row being written, to answer a question the platform asks of
    # itself. Nothing about the caller's entitlement to the environment is
    # decided here — the library's own ownership check still does that, and
    # this read neither consults nor relaxes it.
    case Ash.get(Tenant, owner_ref, authorize?: false) do
      {:ok, %Tenant{plan: plan}} -> plan
      _ -> :free
    end
  end
end
