defmodule Gatehouse.OpenSpec.ChangeFiles do
  @moduledoc """
  An open change holds its documents, its graders and its evidence, and
  nothing else (`verification/FR-1070`). A one-off edit or measurement
  script is bound to a tree that moves on: its effect is the commit's diff,
  and its numbers belong in the change's prose. Archived changes are not
  read. `openspec: [change_files: [extensions:, dirs:, names:]]` adds to
  the allowed sets.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @names ~w(.openspec.yaml contract.yaml .baseline.json)
  @extensions ~w(.md .tsv .txt .png .jpg .svg .html)
  @dirs ~w(contract proposed scr evidence spike measurements)

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    extra = settings[:change_files]

    allowed = %{
      names: @names ++ Keyword.get(extra, :names, []),
      extensions: @extensions ++ Keyword.get(extra, :extensions, []),
      dirs: @dirs ++ Keyword.get(extra, :dirs, [])
    }

    changes = Tree.changes_dir(settings[:root])
    open = MapSet.new(Tree.load(root, settings).entries)

    for path <-
          Gatehouse.SourceRules.files(root, [
            Path.join(changes, "*/**/*"),
            Path.join(changes, "*/**/.*")
          ]),
        [change | segments] = Path.split(Path.relative_to(path, changes)),
        change in open,
        not allowed?(segments, allowed),
        do: %Finding{
          rule: "change files",
          file: path,
          message:
            "not a change's document, grader or evidence: a one-off script belongs in the session's scratchpad, with the command that produced a quoted number written beside it in design.md or tasks.md; graders go under contract/, outputs under evidence/"
        }
  end

  defp allowed?([dir, _ | _] = segments, allowed),
    do: dir in allowed.dirs or name?(List.last(segments), allowed)

  defp allowed?([name], allowed), do: name?(name, allowed)

  defp name?(name, allowed),
    do: name in allowed.names or Path.extname(name) in allowed.extensions
end
