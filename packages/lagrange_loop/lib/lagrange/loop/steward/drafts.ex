defmodule Lagrange.Loop.Steward.Drafts do
  @moduledoc """
  The open drafts of a repository as rows of one steward pass
  (`coding-loop/FR-593`): one `draft` row per open change of status
  `draft`, its id the change and a hash of its directory's files, never
  written to the verdict stream.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Metadata, Tree}

  @doc "The `draft` rows of the open drafts under `root`, of repository `repo`."
  @spec rows(Path.t(), String.t()) :: [map()]
  def rows(root, repo) do
    for change <- Tree.load(root, Gatehouse.OpenSpec.settings(root)).changes,
        Metadata.text(change.metadata, "status") == "draft" do
      %{
        "row" => "draft",
        "repo" => repo,
        "change" => change.id,
        "id" => "draft:#{change.id}:#{hash(Path.join(root, change.dir))}"
      }
    end
  end

  defp hash(dir) do
    files =
      dir
      |> Path.join("**")
      |> Path.wildcard(match_dot: true)
      |> Enum.filter(&File.regular?/1)
      |> Enum.sort()

    files
    |> Enum.reduce(:crypto.hash_init(:sha256), fn file, acc ->
      acc
      |> :crypto.hash_update(Path.relative_to(file, dir) <> <<0>>)
      |> :crypto.hash_update(File.read!(file) <> <<0>>)
    end)
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
    |> binary_part(0, 12)
  end
end
