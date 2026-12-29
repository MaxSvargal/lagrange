defmodule Mix.Tasks.Gatehouse.Openspec.Closed do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Counts the tasks ticked between two commits"
  @moduledoc """
  Prints the number of OpenSpec tasks ticked at TO (default `origin/main`)
  and open or absent at FROM, each task counted once by its change and id, so
  a change archived between the two counts none again.

      mix gatehouse.openspec.closed FROM [--to REF]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    case OptionParser.parse(argv, strict: [to: :string]) do
      {opts, [from], []} ->
        root = Gatehouse.Config.root()
        closed = MapSet.difference(ticked(root, opts[:to] || "origin/main"), ticked(root, from))
        Mix.shell().info(to_string(MapSet.size(closed)))

      _ ->
        Mix.raise("usage: mix gatehouse.openspec.closed FROM [--to REF]")
    end
  end

  defp ticked(root, ref) do
    args = ["grep", "-E", "^[[:space:]]*- \\[x\\] ", ref, "--", "openspec/changes/**/tasks.md"]

    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, status} when status in [0, 1] ->
        for line <- String.split(out, "\n", trim: true),
            [_, change, task] <- [Regex.run(~r{/([^/]+)/tasks\.md:(.*)}, line)],
            %{box: :ticked, id: id} when is_binary(id) <- [Gatehouse.OpenSpec.Tasks.line(task)],
            into: MapSet.new(),
            do: {String.replace(change, ~r/^\d{4}-\d{2}-\d{2}-/, ""), id}

      {out, _} ->
        Mix.raise("gatehouse.openspec.closed: git grep at #{ref} failed:\n" <> out)
    end
  end
end
