defmodule Gatehouse.OpenSpec.SpecBytes do
  @moduledoc """
  Reports each living `spec.md` larger than its row in the `bytes:`
  ceiling, or with no row (`verification/FR-071`, `testing/FR-932`), and
  blocks only on a row naming no living spec (`testing/FR-303`). Rows are `<path> <bytes>`, as
  `Gatehouse.DocRules.read_bytes/1` reads them; with no `bytes:` setting
  the check finds nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.{DocRules, Finding}

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    case Gatehouse.OpenSpec.settings(root)[:bytes] do
      nil ->
        []

      file ->
        text = root |> Path.join(file) |> File.read!()
        ceilings = DocRules.read_bytes(text)
        sizes = sizes(root)
        {stale, _text} = Gatehouse.Bookkeeping.stale(:bytes, text, Map.keys(sizes))

        for(
          {path, size} <- sizes,
          message = message(size, ceilings[path], file),
          do: %Finding{rule: "spec bytes", file: path, message: message}
        ) ++
          for row <- stale,
              do: %Finding{
                rule: "spec bytes",
                file: file,
                message:
                  "#{row.key} is no living spec; `mix gatehouse.openspec.bytes --write` drops the row",
                blocking: true
              }
    end
  end

  defp message(size, nil, file), do: "#{size} bytes and no row in #{file}"

  defp message(size, ceiling, file) when size > ceiling,
    do: "#{size} bytes, over its row of #{ceiling} in #{file}"

  defp message(_size, _ceiling, _file), do: nil

  @doc "Each living `spec.md` under `root`, relative to it, with its size."
  @spec sizes(Path.t()) :: %{String.t() => non_neg_integer()}
  def sizes(root) do
    dir = Gatehouse.OpenSpec.settings(root)[:root]

    for path <- Path.wildcard(Path.join([root, dir, "specs/**/spec.md"])),
        into: %{},
        do: {Path.relative_to(path, root), File.stat!(path).size}
  end

  # Sets every living spec's row to its size rounded up to the next
  # 1,000 bytes, adding a row a spec lacks and dropping one naming no
  # spec; the comment lines stay (`testing/FR-932`).
  @doc false
  @spec reset(Path.t()) :: :ok
  def reset(root) do
    file = Path.join(root, Gatehouse.OpenSpec.settings(root)[:bytes])

    comments =
      file |> File.read!() |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, "#"))

    rows =
      for {path, size} <- Enum.sort(sizes(root)),
          do: "#{path} #{round_up(size)}"

    File.write!(file, Enum.join(comments ++ rows, "\n") <> "\n")
  end

  defp round_up(size), do: div(size + 999, 1000) * 1000

  @doc """
  Lowers each row of the ceiling to its spec's size rounded up as `reset/1`
  rounds it; never raises or adds one.
  """
  @spec write(Path.t()) :: :ok
  def write(root) do
    file = Path.join(root, Gatehouse.OpenSpec.settings(root)[:bytes])
    rounded = Map.new(sizes(root), fn {path, size} -> {path, round_up(size)} end)
    File.write!(file, DocRules.lower_bytes(File.read!(file), rounded))
  end
end
