defmodule Gatehouse.OpenSpec.ContractComparator.Lines do
  @moduledoc """
  The default `Gatehouse.OpenSpec.ContractComparator`: equal values, a list
  holding each approved element, a mapping holding each approved key with
  an additive value, and a `version:` that is not smaller are additive; a
  test file is additive when the approved file's lines occur in it in order.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.OpenSpec.ContractComparator

  @impl true
  def section("version", approved, proposed) when is_number(approved) and is_number(proposed),
    do:
      if(proposed >= approved,
        do: :additive,
        else: {:narrower, "version #{approved} -> #{proposed}"}
      )

  def section(_key, approved, proposed), do: value(approved, proposed)

  @impl true
  def test_file(_path, approved, proposed) do
    case missing(String.split(approved, "\n"), String.split(proposed, "\n"), 1) do
      nil -> :additive
      {n, line} -> {:narrower, "approved line #{n} is gone or out of order: #{String.trim(line)}"}
    end
  end

  defp value(same, same), do: :additive

  defp value(approved, proposed) when is_list(approved) and is_list(proposed) do
    case Enum.find(approved, &(&1 not in proposed)) do
      nil -> :additive
      lost -> {:narrower, "loses #{inspect(lost)}"}
    end
  end

  defp value(approved, proposed) when is_map(approved) and is_map(proposed) do
    Enum.find_value(approved, :additive, fn {key, was} ->
      case Map.fetch(proposed, key) do
        :error ->
          {:narrower, "loses the key #{key}"}

        {:ok, now} ->
          case value(was, now) do
            :additive -> nil
            {:narrower, why} -> {:narrower, "#{key}: #{why}"}
          end
      end
    end)
  end

  defp value(approved, proposed),
    do: {:narrower, "#{inspect(approved)} -> #{inspect(proposed)}"}

  # The first approved line, with its number, that does not follow the
  # previous one in the proposed lines.
  defp missing([], _proposed, _n), do: nil
  defp missing([line | _], [], n), do: {n, line}

  defp missing([line | rest], proposed, n) do
    case Enum.drop_while(proposed, &(&1 != line)) do
      [] -> {n, line}
      [_ | after_line] -> missing(rest, after_line, n + 1)
    end
  end
end
