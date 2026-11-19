defmodule Gatehouse.Tests.LaneTotals do
  @moduledoc """
  The line a prepush prints as each of its lanes ends (`testing/FR-1291`):
  `lane NAME: T tests, A async modules, S sync modules, W s`. `T` is the
  total of the lane's ExUnit result line, the modules are the lane's test
  files (those its arguments name, else every `test/**/*_test.exs` of its
  directory), async when the file says `async: true`. Only reads: it
  changes no test and fails no gate.
  """
  @moduledoc tier: :internal

  @result ~r/^Result: (?:\d+\/)?(\d+) passed|^(\d+) (?:doctests?, )?(?:propert(?:y|ies), )?tests?, \d+ failures?/m

  @doc """
  Prints the totals line of lane `name` in `app_dir`, run with `args`, whose
  output is in `log` and which took `ms`, when `gate` is `"prepush"`.
  """
  @spec print(
          String.t() | nil,
          String.t(),
          Path.t(),
          [String.t()] | term(),
          Path.t(),
          integer(),
          Path.t()
        ) :: :ok
  def print("prepush", name, app_dir, args, log, ms, root) do
    dir = Path.expand(app_dir, root)
    sources = for file <- files(dir, args), {:ok, text} <- [File.read(file)], do: text
    async = Enum.count(sources, &Regex.match?(~r/\basync:\s*true\b/, &1))

    Mix.shell().info(
      "lane #{name}: #{tests(log)} tests, #{async} async modules, " <>
        "#{length(sources) - async} sync modules, #{div(ms + 500, 1000)} s"
    )
  end

  def print(_gate, _name, _app_dir, _args, _log, _ms, _root), do: :ok

  defp files(dir, args) do
    named =
      if is_list(args),
        do: for(arg <- args, String.ends_with?(arg, "_test.exs"), do: Path.expand(arg, dir)),
        else: []

    if named != [],
      do: named,
      else:
        for(
          file <- Gatehouse.SourceRules.listed(dir, ["test/**/*_test.exs"], excluded: true),
          do: Path.join(dir, file)
        )
  end

  # The last result line's total; a log without one counts 0.
  defp tests(log) do
    with {:ok, text} <- File.read(log),
         [_ | _] = found <- Regex.scan(@result, text, capture: :all_but_first) do
      found |> List.last() |> Enum.reject(&(&1 == "")) |> hd() |> String.to_integer()
    else
      _ -> 0
    end
  end
end
