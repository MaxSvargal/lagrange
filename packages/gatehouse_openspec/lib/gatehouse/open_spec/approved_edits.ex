defmodule Gatehouse.OpenSpec.ApprovedEdits do
  @moduledoc """
  A pushed `draft/*` branch may not add, change or delete the `proposal.md`,
  `design.md` or a file under `specs/` of a change whose `.openspec.yaml` on
  the remote's `main` reads any status but `draft` (`verification/FR-1429`),
  for every actor. The pre-push hook hands the pushed draft heads in
  `GATEHOUSE_PUSH_DRAFT` and the remote in `GATEHOUSE_PUSH_REMOTE`; without
  them the check finds nothing. The status is read from the remote's `main`,
  never from the branch.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @guarded ~r/^(?:proposal\.md|design\.md|specs\/.+)$/

  @impl true
  def blocking?, do: true

  @impl true
  def findings(root) do
    heads = String.split(Gatehouse.Config.env("GATEHOUSE_PUSH_DRAFT") || "", " ", trim: true)
    remote = Gatehouse.Config.env("GATEHOUSE_PUSH_REMOTE")

    with [_ | _] <- heads,
         true <- is_binary(remote) and remote != "",
         {:ok, main} <- main(root, remote) do
      changes = Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root])

      heads
      |> Enum.flat_map(&touched(root, main, &1, changes))
      |> Enum.uniq()
      |> Enum.group_by(fn {change, _path} -> change end, fn {_change, path} -> path end)
      |> Enum.flat_map(fn {change, paths} -> refused(root, main, changes, change, paths) end)
    else
      _ -> []
    end
  end

  defp main(root, remote) do
    with {out, 0} <- git(root, ["ls-remote", remote, "refs/heads/main"]),
         [sha | _] <- String.split(out),
         :ok <- present(root, remote, sha) do
      {:ok, sha}
    else
      _ -> :error
    end
  end

  defp present(root, remote, sha) do
    with {_, status} when status != 0 <- git(root, ["cat-file", "-e", sha <> "^{commit}"]),
         {_, 0} <- git(root, ["fetch", "-q", remote, "refs/heads/main"]) do
      :ok
    else
      {_, 0} -> :ok
      _ -> :error
    end
  end

  # The `{change, path}` pairs of `head`'s diff from its merge base with
  # `main` that touch a guarded file of an open change.
  defp touched(root, main, head, changes) do
    with {base, 0} <- git(root, ["merge-base", main, head]),
         {out, 0} <- git(root, ["diff", "--name-only", "--no-renames", String.trim(base), head]) do
      for path <- String.split(out, "\n", trim: true),
          [change, rest] <- [split(path, changes)],
          change != "archive",
          Regex.match?(@guarded, rest),
          do: {change, path}
    else
      _ -> []
    end
  end

  defp split(path, changes) do
    case String.split(path, changes <> "/", parts: 2) do
      ["", rest] -> String.split(rest, "/", parts: 2)
      _ -> nil
    end
  end

  defp refused(root, main, changes, change, paths) do
    case git(root, ["show", "#{main}:#{changes}/#{change}/.openspec.yaml"]) do
      {yaml, 0} ->
        case status(yaml) do
          "draft" ->
            []

          status ->
            [
              %Finding{
                rule: "approved edit",
                file: hd(paths),
                message:
                  "change `#{change}` is `#{status}` on the remote's main and this draft branch " <>
                    "edits #{Enum.join(paths, ", ")}; propose the edit as a new draft change"
              }
            ]
        end

      _ ->
        []
    end
  end

  defp status(yaml) do
    case Regex.run(~r/^status:\s*(\S+)/m, yaml) do
      [_, status] -> status
      _ -> "unknown"
    end
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)
end
