# Writes the deltas of a capability split from the living spec.
#
# Usage: elixir ops/scripts/split_specs.exs CHANGE FROM TO ID... [--specs DIR] [--dir DIR]
#
# IDs are numbers or ranges of the FROM namespace (`128-131 380 383`).
# Each named block of DIR/FROM/spec.md (default openspec/specs) is copied
# byte for byte as an ADDED block into specs/TO/spec.md of the change, and
# its REMOVED entry (heading, Reason, Migration) into specs/FROM/spec.md.
# Exits 1, writing nothing, for an id the living spec does not hold or one
# the change already moves.

Code.require_file("split_blocks.exs", __DIR__)

defmodule SplitSpecs do
  def parse_ids(args, from) do
    Enum.flat_map(args, fn arg ->
      case String.split(arg, "-") do
        [a] -> [id(from, a)]
        [a, b] -> for n <- String.to_integer(a)..String.to_integer(b), do: id(from, n)
      end
    end)
  end

  defp id(from, n) do
    n = if is_binary(n), do: String.to_integer(n), else: n
    "#{from}/FR-#{String.pad_leading(Integer.to_string(n), 3, "0")}"
  end

  def append(path, header, text) do
    File.mkdir_p!(Path.dirname(path))
    current = if File.exists?(path), do: File.read!(path), else: ""

    base =
      if String.contains?(current, header <> "\n"),
        do: String.trim_trailing(current, "\n") <> "\n\n",
        else: current <> header <> "\n\n"

    File.write!(path, base <> text)
  end
end

{opts, rest, _} = OptionParser.parse(System.argv(), strict: [specs: :string, dir: :string])
[change, from, to | idargs] = rest
root = Path.expand(Keyword.get(opts, :dir) || "openspec/changes/#{change}")
specs_dir = Path.expand(Keyword.get(opts, :specs, "openspec/specs"))

ids = SplitSpecs.parse_ids(idargs, from)

source = File.read!(Path.join([specs_dir, from, "spec.md"]))
all = source |> SplitBlocks.section("## Requirements") |> SplitBlocks.blocks()
live = Map.new(all)
order = all |> Enum.map(&elem(&1, 0)) |> Enum.with_index() |> Map.new()

to_path = Path.join(root, "specs/#{to}/spec.md")
from_path = Path.join(root, "specs/#{from}/spec.md")

read_ids = fn path, header ->
  if File.exists?(path),
    do:
      path
      |> File.read!()
      |> SplitBlocks.section(header)
      |> SplitBlocks.blocks()
      |> Enum.map(&elem(&1, 0)),
    else: []
end

done = read_ids.(from_path, "## REMOVED Requirements")

errors =
  Enum.flat_map(ids, fn id ->
    cond do
      not Map.has_key?(live, id) -> ["#{id}: not held by openspec/specs/#{from}/spec.md"]
      id in done -> ["#{id}: already moved by this change"]
      true -> []
    end
  end)

if errors != [] do
  Enum.each(errors, &IO.puts(:stderr, &1))
  System.halt(1)
end

sorted = Enum.sort_by(ids, &order[&1])

added =
  sorted
  |> Enum.map(fn id -> String.trim_trailing(live[id], "\n") <> "\n\n" end)
  |> Enum.join()

removed =
  Enum.map_join(sorted, fn id ->
    [heading | _] = String.split(live[id], "\n", parts: 2)

    """
    #{heading}

    **Reason**: It moves to the `#{to}` capability, which holds its subject, with its id, text and scenarios unchanged.

    **Migration**: None: `#{id}` is held by `openspec/specs/#{to}/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

    """
  end)

SplitSpecs.append(to_path, "## ADDED Requirements", added)
SplitSpecs.append(from_path, "## REMOVED Requirements", removed)
IO.puts("moved #{length(ids)} blocks #{from} -> #{to}")
