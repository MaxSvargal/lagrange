defmodule Lagrange.Engine.Tenants.OnlyWhileActive do
  @moduledoc """
  A trigger job does no work for a tenant that is no longer active
  (`tenancy/FR-018`): its read finds nothing and its generic action is
  cancelled. Reads and actions outside a trigger job are untouched.
  """
  @moduledoc tier: :public

  use Ash.Resource.Preparation

  require Ash.Query

  @impl true
  def supports(_opts), do: [Ash.Query, Ash.ActionInput]

  @impl true
  def prepare(subject, _opts, _context) do
    if trigger_job?(subject) and not Lagrange.Engine.Tenants.active?(subject.tenant),
      do: stop(subject),
      else: subject
  end

  defp trigger_job?(%{tenant: nil}), do: false
  defp trigger_job?(%{context: %{ash_oban: %{job: %Oban.Job{}}}}), do: true
  defp trigger_job?(_subject), do: false

  defp stop(%Ash.Query{} = query), do: Ash.Query.filter(query, false)

  defp stop(%Ash.ActionInput{} = input),
    do:
      Ash.ActionInput.add_error(
        input,
        AshOban.Errors.CancelJob.exception(reason: :tenant_not_active)
      )
end
