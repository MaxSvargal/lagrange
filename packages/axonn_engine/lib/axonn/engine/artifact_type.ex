defmodule Axonn.Engine.ArtifactType do
  @moduledoc """
  The artifact types a row may hold: every type a registered pipeline or the
  engine declares, retired ones included (`agents/FR-399`).
  """
  use Axonn.Engine.Vocabulary, read: :artifact_values
end
