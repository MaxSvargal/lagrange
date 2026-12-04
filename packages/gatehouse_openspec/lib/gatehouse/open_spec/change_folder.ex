defmodule Gatehouse.OpenSpec.ChangeFolder do
  @moduledoc """
  A change folder holds only the entries its schema's `entries:` declares
  (`coding-loop/FR-708`): in a change created on or after the day
  `keep-orchestration-state-in-one-store` was archived, any other entry
  fails, named with the advice to move it under `evidence/`; in an older
  open change it is listed. Archived changes are not read.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Citations, Metadata, Tree}

  @origin "keep-orchestration-state-in-one-store"

  @impl true
  def findings(root), do: findings(root, [])

  @doc false
  @spec findings(Path.t(), keyword()) :: [Finding.t()]
  def findings(root, opts) do
    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))
    since = Keyword.get_lazy(opts, :since, fn -> Citations.since(tree, @origin) end)

    for change <- tree.changes,
        entries = entries(root, tree.dir, change),
        entries != nil,
        file <- Gatehouse.SourceRules.files(root, [change.dir <> "/**/*", change.dir <> "/**/.*"]),
        relative = Path.relative_to(file, change.dir),
        not declared?(relative, entries),
        do: finding(change, file, relative, since && Citations.covered?(change, since))
  end

  defp finding(change, file, relative, true) do
    %Finding{
      rule: "change folder",
      file: file,
      message:
        "#{relative} is no entry the #{schema(change)} schema declares; move it under evidence/",
      blocking: true
    }
  end

  defp finding(change, file, relative, _older) do
    %Finding{
      rule: "change folder",
      file: file,
      message: "#{relative} is no entry the #{schema(change)} schema declares (an older change)",
      advisory: true
    }
  end

  defp declared?(relative, entries) do
    case Path.split(relative) do
      [name] -> name in entries
      [dir | _] -> (dir <> "/") in entries
    end
  end

  defp schema(change), do: Metadata.text(change.metadata, "schema") || "spec-driven"

  defp entries(root, dir, change) do
    name = schema(change)

    [
      Path.join([root, dir, "schemas", name, "schema.yaml"]),
      Path.join(Gatehouse.OpenSpec.Schemas.dir(), "#{name}/schema.yaml")
    ]
    |> Enum.find(&File.regular?/1)
    |> case do
      nil ->
        nil

      path ->
        case YamlElixir.read_from_file(path) do
          {:ok, %{"entries" => entries}} when is_list(entries) -> Enum.map(entries, &to_string/1)
          _ -> nil
        end
    end
  end
end
