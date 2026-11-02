defmodule Lagrange.Platform.ExtensionLayersTest do
  # Sync: node_global, app_env -- `Declaration.load!/0` writes a persistent term and the product is app env.
  use ExUnit.Case, async: false

  alias Lagrange.Platform.Migrations
  alias Lagrange.Product.Declaration

  defmodule Repo do
    def config,
      do:
        Lagrange.Config.get_env(:lagrange_platform, :layers_test_repo, otp_app: :lagrange_kernel)
  end

  defmodule Notes do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def migrations_path, do: "/extensions/notes/migrations"
  end
end
