defmodule Lagrange.Operators.Checks.ActorIsOperator do
  @moduledoc """
  Passes for an enabled `%Lagrange.Operators.Operator{}` and nothing else.

  A struct match, not an attribute check, and it also requires the Ecto
  metadata of a row read from the database, so a hand-built map with
  `__struct__: Operator` does not pass. The admin's `on_mount` loads the
  operator from its own session. The row is read again here, so a struct
  loaded before a disable passes nothing after it (`operators/FR-017`).
  """
  @moduledoc tier: :public
  use Ash.Policy.SimpleCheck

  require Ash.Query

  @impl true
  def describe(_opts), do: "actor is an enabled operator"

  @impl true
  def match?(
        %Lagrange.Operators.Operator{
          id: id,
          disabled_at: nil,
          __meta__: %Ecto.Schema.Metadata{state: :loaded}
        },
        _context,
        _opts
      ) do
    Lagrange.Operators.Operator
    |> Ash.Query.filter(id == ^id and is_nil(disabled_at))
    |> Ash.exists?(authorize?: false)
  end

  def match?(_actor, _context, _opts), do: false
end
