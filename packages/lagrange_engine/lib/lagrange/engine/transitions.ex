defmodule Lagrange.Engine.Transitions do
  @moduledoc """
  Whether an error means *someone else got there first*.

  A transition out of a state can be refused in two places:

    * `AshStateMachine` refuses it, because the row is not in a state this
      transition leaves -- `NoMatchingTransition`;
    * `Lagrange.Resource.Changes.RequireState` refuses it, because the row left
      that state between the read and the `UPDATE` --
      `Ash.Error.Changes.StaleRecord`.

  To a caller these are one fact; which arrives depends on scheduling. Shared
  so the rule is stated in one place.

  ## ⚠️ What it deliberately does not catch

  Everything else. Mapping every error to a refusal once reported a cast
  failure as "this gate is not open" while the gate was open, so this returns
  `false` for anything it does not recognise.
  """
  @moduledoc tier: :public

  @doc """
  True when `reason` is a transition refused because the row had already moved.

  Recurses into Ash's error-class `:errors` lists: the refusal is never the
  outermost thing.
  """
  @spec refused?(term()) :: boolean()
  def refused?(%{errors: errors}) when is_list(errors), do: Enum.any?(errors, &refused?/1)
  def refused?(%AshStateMachine.Errors.NoMatchingTransition{}), do: true
  def refused?(%Ash.Error.Changes.StaleRecord{}), do: true
  def refused?(_reason), do: false
end
