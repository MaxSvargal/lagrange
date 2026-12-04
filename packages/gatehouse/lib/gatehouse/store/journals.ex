defmodule Gatehouse.Store.Journals do
  @moduledoc """
  A tracked journal declares its columns (`coding-loop/FR-709`): each
  register row of merge `union` whose file is in the repository has a
  schema of the form `<id> v<N>: <column>...`, a first line
  `# schema: <schema>`, its path under `append_only:` and `readonly:`
  (`coding-loop/FR-712`) and a writer to name.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.{Finding, Store}

  @schema ~r/^\S+ v\d+: \S/

  @impl true
  def findings(root) do
    config = Gatehouse.Config.read(root)

    case Store.rows(root, config: config) do
      {:ok, rows} ->
        appended = Keyword.get(config, :append_only, [])
        readonly = List.wrap(Keyword.get(config, :readonly, []))

        for %{merge: "union"} = row <- rows,
            File.regular?(Path.join(root, row.path)),
            message <- failures(root, row, appended, readonly),
            do: %Finding{rule: "journal", file: row.path, message: message}

      {:error, duplicates} ->
        for message <- duplicates, do: %Finding{rule: "journal", message: message}
    end
  end

  defp failures(root, row, appended, readonly) do
    expected = "# schema: " <> row.schema

    [
      if(not Regex.match?(@schema, row.schema),
        do: "store #{row.id}: its schema #{inspect(row.schema)} is not `<id> v<N>: <column>...`"
      ),
      if(first_line(Path.join(root, row.path)) != expected,
        do: "its first line is not `#{expected}`; run `#{row.writer}` once to write it"
      ),
      if(row.path not in appended,
        do: "store #{row.id}: #{row.path} is not declared under `append_only:`"
      ),
      if(not Enum.any?(readonly, &Gatehouse.Glob.match?(&1, row.path)),
        do:
          "store #{row.id}: #{row.path} is not a `readonly:` path; an agent writes it through `#{row.writer}`"
      )
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp first_line(path) do
    path |> File.read!() |> String.split("\n", parts: 2) |> hd()
  end
end
