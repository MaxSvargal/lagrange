defmodule AxonnKit.Extensions do
  @moduledoc """
  The PostgreSQL extensions a generated application's Repo installs
  (`sandbox/FR-247`).
  """

  @postgres ~w(vector pg_trgm citext btree_gist unaccent ltree)

  @doc "The extensions the platform creates in every application database."
  @spec postgres() :: [String.t()]
  def postgres, do: @postgres

  @doc "The value of a generated Repo's `installed_extensions/0`."
  @spec installed() :: [String.t()]
  def installed, do: ["ash-functions" | @postgres]
end
