defmodule Lagrange.Engine.Roles.OutputContract.Key do
  @moduledoc """
  One key of a role's reply: its name, the shape the model is shown, and
  whether the role can proceed without it.

  Its own file for `Lagrange.Engine.Pipeline.Stage`'s reason -- a struct cannot be
  used in a module attribute of the module that defines it inline, and the
  contracts are module attributes on the roles.
  """
  @moduledoc tier: :internal

  @type t :: %__MODULE__{
          name: String.t(),
          shape: String.t(),
          required: boolean(),
          non_empty: boolean()
        }

  defstruct [:name, :shape, required: true, non_empty: false]

  @doc false
  @spec new(t() | {String.t(), String.t()} | keyword()) :: t()
  def new(%__MODULE__{} = key), do: key
  def new({name, shape}), do: %__MODULE__{name: name, shape: shape}
  def new(attrs) when is_list(attrs), do: struct!(__MODULE__, attrs)

  @doc """
  The JSON type the key's shape opens with, or `nil` when it opens with
  none: `[` an array, `{` an object, `"` a string, `true` or `false` (bare
  or as a placeholder's first word) a boolean, a digit a number.
  """
  @spec type(t()) :: String.t() | nil
  def type(%__MODULE__{shape: shape}) do
    case String.trim_leading(shape) do
      "[" <> _ -> "array"
      "{" <> _ -> "object"
      "\"" <> _ -> "string"
      opening -> scalar(opening)
    end
  end

  defp scalar(opening) do
    cond do
      opening =~ ~r/\A<?(true|false)\b/ -> "boolean"
      opening =~ ~r/\A-?\d/ -> "number"
      true -> nil
    end
  end
end
