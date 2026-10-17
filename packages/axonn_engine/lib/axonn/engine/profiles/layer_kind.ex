defmodule Axonn.Engine.Profiles.LayerKind do
  @moduledoc "The layer a stored profile layer belongs to: the engine's and every declared one (`agents/FR-428`)."
  use Axonn.Engine.Vocabulary, read: :layer_names
end
