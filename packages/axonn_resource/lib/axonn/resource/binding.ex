defmodule Axonn.Resource.Binding do
  @moduledoc """
  Per-process port lookup (`platform/FR-022`): a value bound in the calling
  process, else in the nearest process along its `Axonn.Owner.chain/0`.
  Compiled for `:test`, the chain is the test kit's.
  """

  @doc "The value under `key` in the calling process's dictionary, else the nearest along its owner chain."
  @spec lookup(term()) :: term()
  if Mix.env() == :test do
    def lookup(key) do
      case Process.get(key) do
        nil -> Axonn.TestKit.Owner.chain() |> tl() |> Enum.find_value(&read(&1, key))
        value -> value
      end
    end
  else
    def lookup(key) do
      case Process.get(key) do
        nil -> Axonn.Owner.chain() |> tl() |> Enum.find_value(&read(&1, key))
        value -> value
      end
    end
  end

  defp read(pid, key) when is_pid(pid) do
    with {:dictionary, dictionary} <- Process.info(pid, :dictionary),
         {^key, value} <- List.keyfind(dictionary, key, 0) do
      value
    else
      _absent -> nil
    end
  end

  defp read(_name, _key), do: nil
end
