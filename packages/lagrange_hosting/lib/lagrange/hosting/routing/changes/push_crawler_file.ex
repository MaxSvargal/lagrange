defmodule Lagrange.Hosting.Routing.Changes.PushCrawlerFile do
  @moduledoc """
  Asks for a route pass once an environment's crawler file is saved or cleared,
  so the edge carries the new text without waiting for the reconciler's timer.

  The text travels inside the route object, which is what keeps a database
  read off the request path, and what makes this push necessary at all.

  This only requests a pass; it never writes the route set itself, since that
  set is written whole by `Lagrange.Hosting.Routing.CaddyReconciler` and a write from here
  would race it.

  The request runs after the transaction, as a cast: it never waits or raises,
  and is a no-op if the reconciler isn't running. The row is stored either
  way, and the timer's next pass carries it.
  """
  use Ash.Resource.Change

  alias Lagrange.Hosting.Routing.CaddyReconciler

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_transaction(changeset, fn
      _changeset, {:ok, file} = result ->
        push(file.environment_id)
        result

      _changeset, error ->
        error
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  @doc false
  @spec push(Ecto.UUID.t()) :: :ok
  def push(_environment_id), do: CaddyReconciler.request()
end
