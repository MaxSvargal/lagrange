defmodule Axonn.Engine.ArtifactType do
  @moduledoc """
  The artifact types a row may hold: every type a registered pipeline or the
  engine declares, retired ones included (`engine/FR-399`).
  """
  @moduledoc tier: :internal
  use Axonn.Engine.Vocabulary, read: :artifact_values
end
