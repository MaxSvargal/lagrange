# verification/FR-1290: prints, of the paths given on stdin one per line,
# those the project's formatter inputs match: the files `mix format` with no
# file argument would format, by the root `.formatter.exs` and the formatter
# files its `subdirectories` name. The pre-commit hook runs it from the top
# level with `elixir`. It loads no Mix project, `deps/` or `_build/`, so it
# starts no compile. A `.formatter.exs` that cannot be evaluated stops it
# with Elixir's error and a non-zero exit.
defmodule Gatehouse.FormatInputs do
  @moduledoc false

  # The same expansion `mix format` makes with no file argument: each input
  # is a wildcard from its formatter's directory with `match_dot: true`, and
  # each `subdirectories` wildcard names the directories whose own
  # `.formatter.exs`, when there is one, adds its inputs the same way.
  def members(prefix \\ []) do
    formatter = Path.join(prefix ++ [".formatter.exs"])

    if prefix == [] and not File.regular?(formatter) do
      MapSet.new()
    else
      opts = eval!(formatter)

      own =
        for input <- List.wrap(opts[:inputs]),
            file <- Path.wildcard(Path.join(prefix ++ [input]), match_dot: true),
            into: MapSet.new(),
            do: Path.expand(file)

      for sub <- List.wrap(opts[:subdirectories]),
          dir <- Path.wildcard(Path.join(prefix ++ [sub])),
          File.exists?(Path.join(dir, ".formatter.exs")),
          reduce: own do
        acc -> MapSet.union(acc, members([dir]))
      end
    end
  end

  defp eval!(formatter) do
    {opts, _binding} = Code.eval_file(formatter)

    if Keyword.keyword?(opts) do
      opts
    else
      raise "Expected #{formatter} to return a keyword list, got: #{inspect(opts)}"
    end
  end
end

members = Gatehouse.FormatInputs.members()

:stdio
|> IO.stream(:line)
|> Stream.map(&String.trim_trailing(&1, "\n"))
|> Stream.reject(&(&1 == ""))
|> Stream.filter(&MapSet.member?(members, Path.expand(&1)))
|> Enum.each(&IO.puts/1)
