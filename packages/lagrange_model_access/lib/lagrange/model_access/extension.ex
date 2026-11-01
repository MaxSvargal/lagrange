defmodule Lagrange.ModelAccess.Extension do
  @moduledoc "Model access as a product registers it (`platform/FR-072`)."
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def children(_options), do: [Lagrange.ModelAccess.Supervisor]

  @impl Lagrange.Extension
  def config_keys,
    do: [
      {:lagrange_engine, Lagrange.Engine,
       [store: [type: :atom, default: Lagrange.Platform.Ports.Store]]}
    ]

  @impl Lagrange.Extension
  def ash_domains, do: [Lagrange.ModelAccess]

  @impl Lagrange.Extension
  def migrations_path, do: Application.app_dir(:lagrange_model_access, "priv/repo/migrations")
end
