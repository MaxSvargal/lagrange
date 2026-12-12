defmodule Lagrange.Loop.Review.Paths do
  @moduledoc """
  What a review session may commit (`coding-loop/FR-1906`, design D3 and
  D7): new drafts of status `draft` with a `## Metric`, up to the cap, and
  edits of open drafts; an edit of any other change or of a path outside
  `openspec/changes/` is refused.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Review.Findings

  @status ~r/^status:\s*(\S+)\s*$/m

  @doc """
  The paths the session wrote in `worktree`, sorted against the changes of
  `base` in `root` with at most `cap` new drafts: `{accepted paths, extended
  drafts, new drafts, refused {path, why}}`.
  """
  @spec sort(pos_integer(), Path.t(), Path.t(), String.t()) ::
          {[String.t()], [String.t()], [String.t()], [{String.t(), String.t()}]}
  def sort(cap, root, worktree, base) do
    paths = written(worktree)

    {changes, outside} =
      Enum.split_with(
        paths,
        &match?(["openspec", "changes", id | _] when id != "archive", Path.split(&1))
      )

    by_id = Enum.group_by(changes, &Enum.at(Path.split(&1), 2))

    {extended, new, refused} = classify(Enum.sort(by_id), root, base, outside)

    {fit, unfit} =
      new
      |> Enum.reverse()
      |> Enum.map(fn {id, files} -> {id, files, unfit(worktree, id)} end)
      |> Enum.split_with(&is_nil(elem(&1, 2)))

    {kept, over} = Enum.split(Enum.map(fit, fn {id, files, _} -> {id, files} end), cap)

    refused =
      refused ++
        for({id, files, why} <- unfit, f <- files, do: {f, "the new change #{id} #{why}"}) ++
        for {_id, files} <- over, f <- files, do: {f, "over the cap of #{cap} drafts"}

    extended = Enum.reverse(extended)
    accepted = Enum.flat_map(kept ++ extended, &elem(&1, 1))
    {accepted, Enum.map(extended, &elem(&1, 0)), Enum.map(kept, &elem(&1, 0)), refused}
  end

  defp classify(by_id, root, base, outside) do
    Enum.reduce(by_id, {[], [], Enum.map(outside, &{&1, "outside openspec/changes"})}, fn
      {id, files}, {ext, new, ref} ->
        case status(Git.run(root, ["show", "#{base}:openspec/changes/#{id}/.openspec.yaml"])) do
          :none -> {ext, [{id, files} | new], ref}
          "draft" -> {[{id, files} | ext], new, ref}
          other -> {ext, new, ref ++ Enum.map(files, &{&1, "edits the #{other} change #{id}"})}
        end
    end)
  end

  defp written(worktree) do
    [["diff", "--name-only", "-z", "HEAD"], ["ls-files", "--others", "--exclude-standard", "-z"]]
    |> Enum.flat_map(fn args ->
      {:ok, out} = Git.run(worktree, args)
      String.split(out, <<0>>, trim: true)
    end)
    |> Enum.uniq()
  end

  defp status({:ok, meta}) do
    case Regex.run(@status, meta) do
      [_, status] -> status
      nil -> "draft"
    end
  end

  defp status({:error, _}), do: :none

  # Why the new change `id` may not be committed, or nil.
  defp unfit(worktree, id) do
    dir = Path.join([worktree, "openspec/changes", id])

    cond do
      status(File.read(Path.join(dir, ".openspec.yaml"))) != "draft" ->
        "is not status draft"

      Findings.section(read(Path.join(dir, "proposal.md"))) == "" ->
        "has no ## Metric"

      true ->
        nil
    end
  end

  defp read(path) do
    case File.read(path) do
      {:ok, text} -> text
      {:error, _} -> ""
    end
  end
end
