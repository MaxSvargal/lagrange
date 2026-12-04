defmodule Lagrange.Storage.Backend.Into do
  @moduledoc "The collectable `Lagrange.Storage.Backend.into/1` answers."
  @moduledoc tier: :internal

  defstruct [:path]

  @type t :: %__MODULE__{path: String.t()}

  defimpl Collectable do
    alias Lagrange.Storage.Backend

    def into(%{path: path} = into) do
      ok!(Backend.write(path, ""), path)

      collector = fn
        acc, {:cont, chunk} ->
          ok!(Backend.append(path, chunk), path)
          acc

        acc, :done ->
          acc

        _acc, :halt ->
          :ok
      end

      {into, collector}
    end

    defp ok!(:ok, _path), do: :ok

    defp ok!({:error, reason}, path),
      do: raise(File.Error, reason: reason, action: "write to", path: path)
  end
end
