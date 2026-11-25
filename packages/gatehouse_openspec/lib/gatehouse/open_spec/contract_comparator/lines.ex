defmodule Gatehouse.OpenSpec.ContractComparator.Lines do
  @moduledoc """
  The default `Gatehouse.OpenSpec.ContractComparator` (`verification/FR-1212`):
  equal values, a list holding each approved element, a mapping holding
  each approved key with an additive value and a `version:` that is not
  smaller are additive; a file is additive when the approved file's lines
  occur in it in order.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.OpenSpec.ContractComparator

  @impl true
  def section(_key, same, same), do: :additive

  def section("version", approved, proposed) when is_number(approved) and is_number(proposed) do
    if proposed >= approved,
      do: :additive,
      else: {:narrower, "version #{proposed} is below #{approved}"}
  end

  def section(key, approved, proposed) when is_list(approved) and is_list(proposed) do
    case Enum.reject(approved, &(&1 in proposed)) do
      [] -> :additive
      [lost | _] -> {:narrower, "#{key} loses #{inspect(lost)}"}
    end
  end

  def section(key, approved, proposed) when is_map(approved) and is_map(proposed) do
    Enum.find_value(Enum.sort(approved), :additive, fn {name, value} ->
      case Map.fetch(proposed, name) do
        :error -> {:narrower, "#{key} loses #{name}"}
        {:ok, other} -> narrower(section("#{key}.#{name}", value, other))
      end
    end)
  end

  def section(key, approved, proposed),
    do: {:narrower, "#{key} changes from #{inspect(approved)} to #{inspect(proposed)}"}

  defp narrower(:additive), do: nil
  defp narrower(verdict), do: verdict

  @impl true
  def test_file(path, approved, proposed) do
    case missing(lines(approved), lines(proposed)) do
      nil -> :additive
      line -> {:narrower, "#{path} loses, or moves, the line #{inspect(line)}"}
    end
  end

  defp lines(text), do: String.split(text, "\n")

  defp missing([], _proposed), do: nil
  defp missing([line | _], []), do: line
  defp missing([line | rest], [line | more]), do: missing(rest, more)
  defp missing(approved, [_ | more]), do: missing(approved, more)
end
