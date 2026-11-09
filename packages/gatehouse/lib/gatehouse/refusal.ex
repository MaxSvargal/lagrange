defmodule Gatehouse.Refusal do
  @moduledoc """
  The `fix:` line that ends a refusal (`verification/FR-1102`): the
  command that repairs it, or the document section that says what to do.

  Every line comes from one table, `priv/refusal_fixes.tsv`, one
  `key<TAB>line` row per refusal key. The commit hooks read it with
  `awk` through `priv/githooks/fix-line`, so a hook starts no VM; Elixir
  callers read it here, compiled in.
  """
  @moduledoc tier: :public

  @table Path.expand("../../priv/refusal_fixes.tsv", __DIR__)
  @external_resource @table

  @rows @table
        |> File.read!()
        |> String.split("\n", trim: true)
        |> Enum.reject(&String.starts_with?(&1, "#"))
        |> Map.new(fn row ->
          [key, line] = String.split(row, "\t", parts: 2)
          {key, line}
        end)

  @doc """
  The `fix:` line of `key`. A key with no row still gets a line, which
  names the missing row, so a refusal never ends without one.
  """
  @spec fix(String.t()) :: String.t()
  def fix(key) do
    case @rows do
      %{^key => line} -> "fix: " <> line
      _ -> "fix: no row for #{key} in priv/refusal_fixes.tsv; add one"
    end
  end

  @doc """
  The friction ledger's row for `key`: the key and its fix line without the
  `fix: ` label (`verification/FR-1106`).
  """
  @spec friction(String.t()) :: Gatehouse.Friction.refusal()
  def friction(key), do: {key, String.replace_prefix(fix(key), "fix: ", "")}

  @doc "The `fix:` lines of `keys`, once each and in order, one per line."
  @spec lines([String.t()]) :: String.t()
  def lines(keys), do: keys |> Enum.uniq() |> Enum.map_join("\n", &fix/1)

  @doc "Every key the table holds."
  @spec keys() :: [String.t()]
  def keys, do: Map.keys(@rows)
end
