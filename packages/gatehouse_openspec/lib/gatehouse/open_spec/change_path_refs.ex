defmodule Gatehouse.OpenSpec.ChangePathRefs do
  @moduledoc """
  A test or support file that loads a path under `openspec/changes/<change>/`
  from its own location (`verification/FR-1428`): a line holding `../` right
  before the path, or `__DIR__` before it. Archiving the change moves the
  directory, so the reference dies only in the full run. `refs/1` lists them;
  as a check it reports each one whose change is not an open change, naming
  the file, the line and the move to `test/support`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.{Finding, OpenSpec}

  @skip ~w(.git .claude _build deps node_modules openspec)
  @path ~r{(?:\.\./|__DIR__.*)openspec/changes/([^/"'\s]+)/}

  @impl true
  def blocking?, do: true

  @impl true
  def findings(root) do
    settings = OpenSpec.settings(root)
    open = Path.join([root, settings[:root], "changes"])

    for %{file: file, line: line, change: change} <- refs(root),
        change != "archive",
        not File.dir?(Path.join(open, change)),
        do: %Finding{
          rule: "change path ref",
          file: file,
          line: line,
          message:
            "names openspec/changes/#{change}/, which is not an open change; " <>
              "move the file it loads to test/support"
        }
  end

  @doc "Every `%{file:, line:, change:}` under `root` that loads a change's path from a test file."
  @spec refs(Path.t()) :: [%{file: String.t(), line: pos_integer(), change: String.t()}]
  def refs(root) do
    root
    |> test_files("")
    |> Enum.sort()
    |> Enum.flat_map(fn file ->
      for {text, line} <-
            file |> then(&Path.join(root, &1)) |> File.stream!() |> Enum.with_index(1),
          [_, change] <- [Regex.run(@path, text)],
          do: %{file: file, line: line, change: change}
    end)
  end

  defp test_files(root, dir) do
    case File.ls(Path.join(root, dir)) do
      {:ok, names} ->
        Enum.flat_map(names, fn name ->
          path = Path.join(dir, name)

          cond do
            name in @skip -> []
            File.dir?(Path.join(root, path)) -> test_files(root, path)
            test_file?(path) -> [path]
            true -> []
          end
        end)

      {:error, _} ->
        []
    end
  end

  defp test_file?(path),
    do: Path.extname(path) in [".ex", ".exs"] and "test" in Path.split(Path.dirname(path))
end
