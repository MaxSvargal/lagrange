defmodule Lagrange.ModelAccess.Changes.Validate do
  @moduledoc """
  The models port's judgement of a tier binding or plan cap, before any
  version is written (`model-access/FR-028`, `engine/FR-441`):

    * `Lagrange.ModelAccess.Tier` -- `Catalog.check/2` for the model and
      provider;
    * `Lagrange.ModelAccess.PlanCap` -- an effort from the catalog.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Profiles.Changes.Validate
  alias Lagrange.ModelAccess.Catalog

  @doc "The problems with a changeset's row, each `{field, message}`."
  @spec problems(Ash.Changeset.t()) :: [{atom(), String.t()}]
  def problems(%{resource: Lagrange.ModelAccess.Tier} = changeset) do
    model = Ash.Changeset.get_attribute(changeset, :model)
    provider = Ash.Changeset.get_attribute(changeset, :provider)

    case Catalog.check(model, provider) do
      :ok -> []
      {:error, reason} -> [{:model, Validate.refusal(reason, model, provider)}]
    end
  end

  def problems(%{resource: Lagrange.ModelAccess.PlanCap} = changeset) do
    max_effort = Ash.Changeset.get_attribute(changeset, :max_effort)

    if is_nil(max_effort) or Catalog.effort_rank(max_effort),
      do: [],
      else: [{:max_effort, "is not an effort (#{Enum.join(Catalog.efforts(), ", ")})"}]
  end

  def problems(_changeset), do: []
end
