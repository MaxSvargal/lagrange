defmodule LagrangeHost.Tee do
  @moduledoc """
  A collectable that passes everything into `into` and keeps the last `keep` bytes, so a
  command's output streams to the person and can still be read after it exits
  (`deployment/FR-9343`).
  """
  @moduledoc tier: :internal

  defstruct into: nil, keep: 262_144, text: ""

  @type t :: %__MODULE__{into: Collectable.t(), keep: pos_integer(), text: String.t()}

  @doc "A tee into `into`."
  @spec new(Collectable.t(), pos_integer()) :: t()
  def new(into, keep \\ 262_144), do: %__MODULE__{into: into, keep: keep}

  @doc "The text a command's runner returned: a tee's kept tail, a binary as it is."
  @spec text(term()) :: String.t()
  def text(%__MODULE__{text: text}), do: text
  def text(text) when is_binary(text), do: text
  def text(_other), do: ""

  defimpl Collectable do
    def into(%{into: into} = tee) do
      {inner, fun} = Collectable.into(into)

      {{%{tee | text: ""}, inner},
       fn
         {tee, inner}, {:cont, chunk} ->
           {%{tee | text: tail(tee.text <> IO.chardata_to_string(chunk), tee.keep)},
            fun.(inner, {:cont, chunk})}

         {tee, inner}, :done ->
           %{tee | into: fun.(inner, :done)}

         {_tee, inner}, :halt ->
           fun.(inner, :halt)
       end}
    end

    defp tail(text, keep) when byte_size(text) <= keep, do: text
    defp tail(text, keep), do: binary_part(text, byte_size(text) - keep, keep)
  end
end
