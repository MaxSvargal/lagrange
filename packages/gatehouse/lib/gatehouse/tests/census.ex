defmodule Gatehouse.Tests.Census do
  @moduledoc """
  The test boundary census (`coding-loop/FR-1907`): per package under
  `packages/` and `apps/`, its test files, those that replace a tool
  boundary with a stand-in, those that drive a real tool and those tagged
  `real_boundary`.
  """

  @stand_in [
    ~r/\b(?:cmd|run|send|git):\s*(?:fn\b|&)/,
    ~r/\bFile\.chmod!?\(/,
    ~r/\b[A-Z][A-Za-z0-9_.]*(?:Fake|Stub)\b/
  ]

  @real [
    ~r/\bSystem\.cmd\(\s*"(?:git|mix)"/,
    ~r/\bEcto\.Adapters\.SQL\.Sandbox\b/,
    ~r/\breal_boundary:/
  ]

  @real_boundary ~r/\breal_boundary:/

  @type row :: %{
          package: String.t(),
          files: non_neg_integer(),
          stand_in: non_neg_integer(),
          real: non_neg_integer(),
          real_boundary: non_neg_integer()
        }

  @doc "One row per package of `root` with a test directory, by package name."
  @spec rows(Path.t()) :: [row()]
  def rows(root) do
    root
    |> Gatehouse.SourceRules.listed(
      ["packages/*/test/**/*_test.exs", "apps/*/test/**/*_test.exs"],
      excluded: true
    )
    |> Enum.group_by(&Enum.at(Path.split(&1), 1))
    |> Enum.sort()
    |> Enum.map(fn {package, paths} ->
      texts = Enum.map(paths, &File.read!(Path.join(root, &1)))

      %{
        package: package,
        files: length(texts),
        stand_in: Enum.count(texts, &any?(@stand_in, &1)),
        real: Enum.count(texts, &any?(@real, &1)),
        real_boundary: Enum.count(texts, &Regex.match?(@real_boundary, &1))
      }
    end)
  end

  @doc "The rows as text: a header, then one tab-separated line per package."
  @spec render([row()]) :: String.t()
  def render(rows) do
    lines =
      for r <- rows,
          do: Enum.join([r.package, r.files, r.stand_in, r.real, r.real_boundary], "\t")

    Enum.join(["package\tfiles\tstand_in\treal\treal_boundary" | lines], "\n") <> "\n"
  end

  defp any?(patterns, text), do: Enum.any?(patterns, &Regex.match?(&1, text))
end
