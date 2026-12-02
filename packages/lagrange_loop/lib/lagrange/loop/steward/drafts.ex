defmodule Lagrange.Loop.Steward.Drafts do
  @moduledoc """
  The open drafts of a repository as rows of one steward pass
  (`coding-loop/FR-593`): one `draft` row per open change of status
  `draft`, its id the change and a hash of its directory's files, never
  written to the verdict stream; and the fixed rule that approves a
  process draft or names why not (`coding-loop/FR-594`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Approve, GraphCheck, Metadata, Related, Tree}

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

  @doc """
  The fixed rule of `coding-loop/FR-594` for open draft `id` under `root`:
  `:ok` when it is `level: process`, `Approve` in check mode holds it
  approvable, its `## Open Questions` say only `None.`, and no other open
  change duplicates it (a graph `overlap`, or a term score at or above
  `ratio` of its own); else `{:escalate, "approve rule", text}` naming the
  first test that fails.
  """
  @spec rule(Path.t(), String.t(), number()) :: :ok | {:escalate, String.t(), String.t()}
  def rule(root, id, ratio) do
    Enum.find_value([:level, :check, :questions, :duplicate], :ok, fn test ->
      case run(test, root, id, ratio) do
        :ok ->
          nil

        {:error, why} ->
          {:escalate, "approve rule", "draft #{id} fails the test #{test}: #{why}"}
      end
    end)
  end

  defp run(test, root, id, ratio) do
    test(test, root, id, ratio)
  rescue
    error -> {:error, "the test raised #{Exception.message(error)}"}
  end

  defp test(:level, root, id, _ratio) do
    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))

    case Enum.find(tree.changes, &(&1.id == id)) do
      nil ->
        {:error, "no open change named #{id}"}

      change ->
        case Metadata.text(change.metadata, "level") do
          "process" -> :ok
          level -> {:error, "its level is #{level || "unset"}, not process"}
        end
    end
  end

  defp test(:check, root, id, _ratio) do
    case Approve.approve(root, [id], by: :orchestrator, check: true) do
      {:ok, %{approved: [^id]}} -> :ok
      {:ok, %{refused: refused}} -> {:error, Enum.map_join(refused, "; ", &elem(&1, 1))}
      {:error, reason} -> {:error, reason}
    end
  end

  defp test(:questions, root, id, _ratio) do
    dir = Path.join([root, Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root]), id])

    open =
      for file <- ["design.md", "proposal.md"],
          body = questions(Path.join(dir, file)),
          body not in [nil, "", "None."],
          do: file

    if open == [],
      do: :ok,
      else: {:error, "#{Enum.join(open, " and ")} hold open questions under ## Open Questions"}
  end

  defp test(:duplicate, root, id, ratio) do
    {:ok, report} = GraphCheck.run(root, id)

    case Enum.find(report.findings, &(&1.kind == "overlap")) do
      %{changes: changes, message: message} ->
        {:error, "it overlaps #{Enum.join(changes -- [id], ", ")}: #{message}"}

      nil ->
        near(root, id, ratio)
    end
  end

  defp near(root, id, ratio) do
    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))
    ids = Enum.map(tree.changes, & &1.id)
    scores = Related.score(root, {:change, id}, ids)
    own = scores[id] || 0.0

    case Enum.max_by(Map.delete(scores, id), &elem(&1, 1), fn -> nil end) do
      {other, score} when own > 0 and score >= ratio * own ->
        {:error,
         "it duplicates #{other}, which scores #{Float.round(score, 3)} against its own " <>
           "#{Float.round(own, 3)} (duplicate_ratio #{ratio})"}

      _ ->
        :ok
    end
  end

  defp questions(path) do
    with {:ok, text} <- File.read(path),
         [_, body] <- Regex.run(~r/^## Open Questions[ \t]*\n(.*?)(?=^## |\z)/ms, text) do
      String.trim(body)
    else
      _ -> nil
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
