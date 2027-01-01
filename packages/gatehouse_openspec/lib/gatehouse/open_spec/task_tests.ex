defmodule Gatehouse.OpenSpec.TaskTests do
  @moduledoc """
  The test files the tasks a lane ticked name after `Verify` in the `tasks.md` of its changes,
  for `mix gatehouse.handback --quick --tests` (`gates/FR-2003`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.Base
  alias Gatehouse.OpenSpec.Tasks

  @test ~r/[\w.\/-]+_test\.exs/
  @cd ~r/\bcd ([\w.\/-]+)/

  @doc "The files, from `root`; a path no single file of the tree answers to stays as written."
  @spec files(Path.t(), String.t()) :: [Path.t()]
  def files(root, base) do
    changes = Path.join(Gatehouse.OpenSpec.settings(root)[:root], "changes")

    texts =
      for {:ok, paths} <- [Base.changes(root, base)],
          {_kind, path} <- paths,
          path == Path.join([changes, Path.basename(Path.dirname(path)), "tasks.md"]),
          text <- ticked(root, base, path),
          [_, verify] <- [String.split(text, "Verify", parts: 2)],
          do: verify

    tree = if texts == [], do: [], else: tree(root)
    for text <- texts, [name] <- Regex.scan(@test, text), uniq: true, do: place(name, text, tree)
  end

  defp ticked(root, base, path) do
    held =
      case Base.show(root, base, path) do
        {:ok, body} -> done(body)
        :error -> []
      end

    case File.read(Path.join(root, path)) do
      {:ok, body} ->
        for {key, text} <- done(body), key not in Enum.map(held, &elem(&1, 0)), do: text

      _ ->
        []
    end
  end

  defp done(body),
    do: for(%{box: :ticked} = task <- Tasks.parse(body), do: {task.id || task.text, task.text})

  defp place(name, text, tree) do
    from = for [_, dir] <- Regex.scan(@cd, text), do: Path.join(dir, name)

    case Enum.find([name | from], &(&1 in tree)) ||
           Enum.filter(tree, &String.ends_with?(&1, "/" <> name)) do
      [one] -> one
      many when is_list(many) -> name
      path -> path
    end
  end

  defp tree(root) do
    args = ["ls-files", "--cached", "--others", "--exclude-standard", "--", "*_test.exs"]
    {out, 0} = System.cmd("git", args, cd: root)
    String.split(out, "\n", trim: true)
  end
end
