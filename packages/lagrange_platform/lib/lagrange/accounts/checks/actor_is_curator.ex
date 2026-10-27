defmodule Lagrange.Accounts.Checks.ActorIsCurator do
  @moduledoc """
  The actor's **stored** row carries the platform role `:curator`.

  The role is read from the database on every check, never from the actor
  struct: a session holds the user loaded at sign-in, and a revocation must
  land on the next request without signing them out.

  A policy may use this only where a requirement grants the role something by
  name.
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  require Ash.Query

  alias Lagrange.Accounts.User

  @impl true
  def describe(_opts), do: "the actor's stored platform role is :curator"

  @impl true
  def match?(%User{id: id}, _context, _opts), do: curator?(id)
  def match?(_actor, _context, _opts), do: false

  @doc "Whether the user with `id` holds the curator role right now."
  @spec curator?(Ecto.UUID.t()) :: boolean()
  def curator?(id) do
    User
    |> Ash.Query.filter(id == ^id and platform_role == :curator)
    |> Ash.exists?(authorize?: false)
  end
end
