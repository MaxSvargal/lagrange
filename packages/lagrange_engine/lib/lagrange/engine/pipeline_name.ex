defmodule Lagrange.Engine.PipelineName do
  @moduledoc """
  The pipeline a run records (`agents/FR-393`): every registered pipeline's
  declared name, plus the retired names stored runs still carry
  (`agents/FR-395`).
  """
  @moduledoc tier: :internal
  use Lagrange.Engine.Vocabulary, read: :stored_names
end
