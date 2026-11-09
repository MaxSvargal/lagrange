defmodule Lagrange.Loop.Limits do
  @moduledoc """
  The machine's limit of loops at once (`coding-loop/FR-012`), which the
  watch obeys before it starts a loop (`coding-loop/FR-016`). An unset
  limit is none.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Store.Setting

  @doc "The limit of turns at once, or `nil` when none is set."
  @spec turns() :: pos_integer() | nil
  def turns do
    case Ash.get(Setting, "turns") do
      {:ok, %{value: v}} when is_binary(v) -> String.to_integer(v)
      _ -> nil
    end
  end

  @doc "Sets the limit of turns at once; `nil` clears it."
  @spec set_turns(pos_integer() | nil) :: :ok
  def set_turns(nil) do
    case Ash.get(Setting, "turns") do
      {:ok, setting} -> Ash.destroy!(setting)
      _ -> :ok
    end

    :ok
  end

  def set_turns(n) when is_integer(n) and n > 0 do
    Ash.create!(Setting, %{key: "turns", value: Integer.to_string(n)}, action: :put)
    :ok
  end
end
