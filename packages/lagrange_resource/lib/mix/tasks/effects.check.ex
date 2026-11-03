defmodule Mix.Tasks.Effects.Check do
  use Boundary, classify_to: Lagrange.Resource
  @shortdoc "Reports external calls and after-commit enqueues made from a resource change"

  @moduledoc """
  Runs `Lagrange.Resource.Effects.Check` over every `lib` the given globs name
  under the project root, `lib` by default (`platform/FR-023`).
  Reports (exit 0) a finding the allowance in `ops/baselines/effects_check.tsv` does
  not hold, and an allowance line no finding matches, so the allowance
  only shrinks.

      mix effects.check [LIB_GLOB...]
  """
  use Mix.Task

  alias Lagrange.Resource.Effects.Check

  @allowance "ops/baselines/effects_check.tsv"

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("loadconfig")
    root = root()
    globs = if argv == [], do: ["lib"], else: argv

    findings =
      globs
      |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
      |> Enum.sort()
      |> Enum.flat_map(fn lib ->
        lib
        |> Check.scan()
        |> Enum.map(&%{&1 | file: Path.relative_to(Path.join(lib, &1.file), root)})
      end)

    allowed = allowance(Path.join(root, @allowance))
    found = MapSet.new(findings, &{&1.file, &1.call})
    new = Enum.reject(findings, &MapSet.member?(allowed, {&1.file, &1.call}))
    stale = allowed |> MapSet.difference(found) |> Enum.sort()

    Enum.each(new, fn finding ->
      Mix.shell().error("#{finding.file}:#{finding.line}: #{finding.kind}: #{finding.call}")
    end)

    Enum.each(stale, fn {file, call} ->
      Mix.shell().error("#{@allowance}: no longer found, drop the line: #{file}\t#{call}")
    end)

    if new == [] and stale == [] do
      Mix.shell().info("effects.check: #{length(findings)} allowed finding(s), none new")
    else
      text = message(length(new), length(stale))
      Mix.shell().info("reported: " <> text)
      {:warned, text}
    end
  end

  @doc "The report text for `new` findings and `stale` allowance lines."
  def message(new, stale) do
    "effects.check: #{new} new finding(s), #{stale} stale allowance line(s)\n" <>
      "Fix: declare each new call above in its resource's `effects` section " <>
      "(docs/agents/conventions.md); drop each stale line from #{@allowance}"
  end

  defp root do
    case Mix.Project.config()[:build_path] do
      nil -> File.cwd!()
      build -> build |> Path.expand() |> Path.dirname()
    end
  end

  defp allowance(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            not String.starts_with?(line, "#"),
            [file, call | _reason] = String.split(line, "\t"),
            into: MapSet.new(),
            do: {file, call}

      {:error, :enoent} ->
        MapSet.new()
    end
  end
end
