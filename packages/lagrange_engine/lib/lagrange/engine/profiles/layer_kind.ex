defmodule Lagrange.Engine.Profiles.LayerKind do
  @moduledoc "The layer a stored profile layer belongs to: the engine's and every declared one (`engine/FR-428`)."
  @moduledoc tier: :internal
  use Lagrange.Engine.Vocabulary, read: :layer_names
end
