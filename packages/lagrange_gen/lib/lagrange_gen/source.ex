defmodule LagrangeGen.Source do
  @moduledoc "Source text placed in a term a generator `inspect`s, written there as it is."

  defstruct [:text]

  @doc "`text`, written as it is where `inspect/2` meets it."
  @spec raw(String.t()) :: %__MODULE__{text: String.t()}
  def raw(text) when is_binary(text), do: %__MODULE__{text: text}

  defimpl Inspect do
    def inspect(%{text: text}, _opts), do: text
  end
end
