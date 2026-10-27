defmodule Lagrange.Engine.Pass do
  @moduledoc """
  The passes of a role that runs more than once in a run's pipeline, as one
  `Ash.Type.Enum` (`agents/FR-268`), declared in the configured pipeline's
  `roles` section (`agents/FR-392`). A role with one pass records `nil`.
  The pipeline's verifiers refuse a stage naming a pass it does not declare.
  """
  @moduledoc tier: :internal
  use Lagrange.Engine.Vocabulary, read: :pass_values
end
