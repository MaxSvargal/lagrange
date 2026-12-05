defmodule Gatehouse.Bookkeeping.Raises do
  @moduledoc """
  A raised limit is a decision someone can read (`verification/FR-1093`): a
  limit row whose value is higher than where HEAD left the base ends in
  `# change: <id>`, and a raised row without that tail fails. An access
  matrix row turning from `refuse` to `allow` is a raise too
  (`verification/FR-1234`). A new row, a
  new file, a debt file and a row whose value is not a number need no
  tail. A run with no base to diff against reads no raise. An access matrix
  row that turns from `refuse` to `allow` is raised (`verification/FR-1234`).

  `gatehouse_openspec` checks that the named change exists and that its
  design names the row's file or key.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.{Base, Bookkeeping, Finding, Touched}

  @type raise :: %{
          file: String.t(),
          line: pos_integer(),
          key: String.t(),
          from: String.t(),
          to: String.t(),
          change: String.t() | nil
        }

  @impl true
  def blocking?, do: true

  @impl true
  def findings(root) do
    for raise <- raised(root), raise.change == nil do
      %Finding{
        rule: "raise",
        file: raise.file,
        line: raise.line,
        blocking: true,
        message:
          "#{name(raise)}rose from #{raise.from} to #{raise.to}; end the row with `# change: <id>` " <>
            "naming the change whose design decided it, or keep it at #{raise.from}"
      }
    end
  end

  @doc "Each limit row under `root` whose value is above its value at the base, tail or not."
  @spec raised(Path.t()) :: [raise()]
  def raised(root) do
    settings = Bookkeeping.settings(root)

    case {settings.ratchets, Touched.files(root)} do
      {[], _} -> []
      {_, :all} -> []
      {_, touched} -> touched |> Enum.sort() |> Enum.flat_map(&file(root, &1, settings))
    end
  end

  defp file(root, path, settings) do
    with options when is_list(options) <- Bookkeeping.ratchet(path, settings),
         false <- options[:debt] == true,
         kind when kind != nil <- Bookkeeping.kind(path, settings),
         {:ok, base} <- Base.show(root, Base.ref(root), path),
         {:ok, text} <- File.read(Path.join(root, path)) do
      old = Bookkeeping.rows(Bookkeeping.parse(path, base, settings))

      for {n, row} <- Bookkeeping.numbered(kind, text),
          was = old[row.key],
          was != nil,
          above?(was.values, row.values),
          do: %{
            file: path,
            line: n,
            key: row.key,
            from: Enum.join(was.values, " "),
            to: Enum.join(row.values, " "),
            change: row.change
          }
    else
      _ -> []
    end
  end

  defp above?(["refuse" | _], ["allow" | _]), do: true

  defp above?([old | _], [new | _]) do
    case {rank(old), rank(new)} do
      {{o, ""}, {n, ""}} -> n > o
      _ -> false
    end
  end

  defp above?(_old, _new), do: false

  defp rank("refuse"), do: {0, ""}
  defp rank("allow"), do: {1, ""}
  defp rank(value), do: Integer.parse(value)

  defp name(%{key: ""}), do: ""
  defp name(%{key: key}), do: "`#{String.replace(key, "\t", " ")}` "
end
