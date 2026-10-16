defmodule Axonn.Resource.Binding do
  @moduledoc """
  Per-process port lookup (`platform/FR-022`): a value bound in the calling
  process, else in the nearest process along its `$callers`.
  """

  @doc "The value under `key` in the calling process's dictionary, else the nearest of its `$callers`'."
  @spec lookup(term()) :: term()
  def lookup(key) do
    case Process.get(key) do
      nil -> Enum.find_value(Process.get(:"$callers", []), &read(&1, key))
      value -> value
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
