defmodule Lagrange.Engine.Validations.RunHome do
  @moduledoc """
  Where a run belongs (`agents/FR-398`): a run of a pipeline with a
  conversation needs a thread and a project; a run of one without is
  admitted only by an enabled operator, in their house tenant. Every refusal
  names the pipeline; a run with none is left to `SettlePipeline`'s refusal.

  `house?: true` on `:admit_house`, `false` on `:admit`. `flow?: true` on
  `:admit_flow` (`agents/FR-464`): a flow has no conversation and runs in
  the tenant that admits it.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Engine.Pipelines

  @impl true
  def init(opts), do: {:ok, Keyword.put_new(opts, :house?, false)}

  @impl true
  def validate(changeset, opts, context) do
    case Pipelines.name(Ash.Changeset.get_attribute(changeset, :pipeline)) do
      nil -> :ok
      pipeline -> home(changeset, pipeline, opts, context)
    end
  end

  defp home(changeset, pipeline, opts, context) do
    conversation? = Pipelines.conversation?(pipeline)

    case {opts[:flow?] == true, opts[:house?], conversation?} do
      {true, _house?, true} ->
        refuse(:pipeline, "the #{pipeline} pipeline is not a flow")

      {true, _house?, false} ->
        :ok

      {false, house?, conversation?} ->
        placed(changeset, pipeline, context, house?, conversation?)
    end
  end

  defp placed(changeset, pipeline, context, house?, conversation?) do
    case {house?, conversation?} do
      {false, true} -> threaded(changeset, pipeline)
      {false, false} -> refuse(:pipeline, "the #{pipeline} pipeline runs only in a house tenant")
      {true, true} -> refuse(:thread_id, "the #{pipeline} pipeline needs a thread and a project")
      {true, false} -> housed(changeset, pipeline, context)
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp threaded(changeset, pipeline) do
    if Ash.Changeset.get_attribute(changeset, :thread_id) &&
         Ash.Changeset.get_attribute(changeset, :project_id),
       do: :ok,
       else: refuse(:thread_id, "the #{pipeline} pipeline needs a thread and a project")
  end

  defp housed(changeset, pipeline, %{actor: actor}) do
    with true <- Lagrange.Resource.operator?(actor),
         %{disabled_at: nil, house_tenant_id: house} when is_binary(house) <- actor,
         true <- to_string(Ash.Changeset.get_attribute(changeset, :tenant_id)) == house do
      :ok
    else
      _not_the_house -> operator_only(pipeline)
    end
  end

  defp housed(_changeset, pipeline, _context), do: operator_only(pipeline)

  defp operator_only(pipeline),
    do:
      refuse(
        :tenant_id,
        "the #{pipeline} pipeline runs only for an operator, in their house tenant"
      )

  defp refuse(field, message), do: {:error, field: field, message: message}
end
