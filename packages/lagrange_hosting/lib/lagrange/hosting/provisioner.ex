defmodule Lagrange.Hosting.Provisioner do
  @moduledoc """
  The `db.provisioner` operator command (`platform/FR-225`): creates or
  reasserts the provisioning role on the `:sandbox_database` server, which
  creates sandbox databases and roles, and gives `template1` the `vector`
  extension every sandbox database inherits.
  """
  @moduledoc tier: :public

  alias Lagrange.Platform.Release.Database

  @doc "Runs as `LAGRANGE_DB_SUPERUSER`; without it the host provisioned the role."
  @spec run() :: {:ok, String.t()} | {:error, String.t()}
  def run do
    {:ok, _apps} = Application.ensure_all_started(:postgrex)
    provisioner = Lagrange.Config.fetch_env!(:lagrange_hosting, :sandbox_database)

    case Database.superuser_config(provisioner) do
      nil ->
        {:ok, "LAGRANGE_DB_SUPERUSER unset; the host provisioned the provisioner"}

      super ->
        with {:ok, role} <- Database.role(super, provisioner, bootstrap: true),
             {:ok, vector} <-
               Database.with_conn(Keyword.put(super, :database, "template1"), &template_vector/1) do
          {:ok, "#{role}; #{vector}"}
        else
          {:error, reason} -> {:error, "db.provisioner -- #{inspect(reason)}"}
        end
    end
  end

  defp template_vector(conn) do
    case Postgrex.query(conn, "CREATE EXTENSION IF NOT EXISTS vector", []) do
      {:ok, _} ->
        {:ok, "template1: vector"}

      {:error, %Postgrex.Error{postgres: %{code: code}}}
      when code in [:feature_not_supported, :undefined_file] ->
        {:ok, "template1: vector not available on this server"}

      {:error, error} ->
        {:error, error}
    end
  end
end
