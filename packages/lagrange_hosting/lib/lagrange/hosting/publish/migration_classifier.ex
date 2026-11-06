defmodule Lagrange.Hosting.Publish.MigrationClassifier do
  @moduledoc """
  The old name of `Lagrange.Platform.MigrationClassifier`, kept for one
  release so callers move without a break (`deployment/FR-072`).
  """
  @moduledoc tier: :public

  alias Lagrange.Platform.MigrationClassifier

  @doc "See `Lagrange.Platform.MigrationClassifier.classify/1`."
  @deprecated "Use Lagrange.Platform.MigrationClassifier.classify/1"
  defdelegate classify(source), to: MigrationClassifier

  @doc "See `Lagrange.Platform.MigrationClassifier.analyze/1`."
  @deprecated "Use Lagrange.Platform.MigrationClassifier.analyze/1"
  defdelegate analyze(source), to: MigrationClassifier

  @doc "See `Lagrange.Platform.MigrationClassifier.version_from_path/1`."
  @deprecated "Use Lagrange.Platform.MigrationClassifier.version_from_path/1"
  defdelegate version_from_path(path), to: MigrationClassifier
end
