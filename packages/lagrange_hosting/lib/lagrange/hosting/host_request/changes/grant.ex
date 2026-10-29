defmodule Lagrange.Hosting.HostRequest.Changes.Grant do
  @moduledoc """
  The grant half of `:allow`: a `:person` `Lagrange.Hosting.NetworkGrant` for the
  request's host and port, created as the allowing actor inside the same
  transaction that closes the request. A grant the platform refuses fails the
  allow, and the request stays open.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, context) do
    Ash.Changeset.after_action(changeset, fn _changeset, request ->
      params = %{
        project_ref: request.project_ref,
        kind: :host,
        host: request.host,
        port: request.port,
        source: :person
      }

      case Lagrange.Hosting.grant_network(params, Ash.Context.to_opts(context)) do
        {:ok, _grant} -> {:ok, request}
        {:error, error} -> {:error, error}
      end
    end)
  end
end
