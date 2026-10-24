defmodule Gatehouse.OpenSpec.SpecBytes do
  @moduledoc """
  Reports each living `spec.md` larger than its row in the `bytes:`
  ceiling, or with no row (`verification/FR-071`); it never blocks. Rows are `<path> <bytes>`, as
  `Gatehouse.DocRules.read_bytes/1` reads them; with no `bytes:` setting
  the check finds nothing.
  """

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
        ceilings = root |> Path.join(file) |> File.read!() |> DocRules.read_bytes()
        for {path, size} <- sizes(root), message = message(size, ceilings[path], file),
            do: %Finding{rule: "spec bytes", file: path, message: message}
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

  @doc "Lowers each row of the ceiling to its spec's size; never raises or adds one."
  @spec write(Path.t()) :: :ok
  def write(root) do
    file = Path.join(root, Gatehouse.OpenSpec.settings(root)[:bytes])
    File.write!(file, DocRules.lower_bytes(File.read!(file), sizes(root)))
  end
end
