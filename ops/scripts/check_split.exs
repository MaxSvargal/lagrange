# Proves a capability split moves requirement blocks byte for byte.
#
# Usage: elixir ops/scripts/check_split.exs CHANGE [--keep ID...] [--specs DIR] [--dir DIR]
#
# Checks, for the deltas of openspec/changes/CHANGE (or of --dir DIR):
#   1. every ADDED block equals the living block of the same id byte for
#      byte, read from the spec of the id's namespace
#      (`coding-loop/FR-128` reads DIR/coding-loop/spec.md; --specs DIR
#      defaults to openspec/specs). The last block of a delta file compares
#      with its trailing newlines collapsed, since the end of a file has no
#      following heading;
#   2. every REMOVED id has exactly one ADDED block, and the reverse;
#   3. no id is ADDED to two capabilities;
#   4. no id named by --keep is moved.
# Exits 0 when all hold, else 1 naming each id.

Code.require_file("split_blocks.exs", __DIR__)

{opts, rest, _} =
  OptionParser.parse(System.argv(), strict: [keep: :keep, specs: :string, dir: :string])

[change] = rest
root = Keyword.get(opts, :dir) || "openspec/changes/#{change}"
root = Path.expand(root)
specs_dir = Path.expand(Keyword.get(opts, :specs, "openspec/specs"))
keep = Keyword.get_values(opts, :keep)
living = SplitBlocks.living(specs_dir)

deltas =
  for dir <- Path.wildcard(Path.join(root, "specs/*")),
      File.regular?(Path.join(dir, "spec.md")),
      do: {Path.basename(dir), File.read!(Path.join(dir, "spec.md"))}

removed =
  for {cap, text} <- deltas,
      {id, _} <- text |> SplitBlocks.section("## REMOVED Requirements") |> SplitBlocks.blocks(),
      do: {cap, id}

added =
  for {cap, text} <- deltas,
      bs = text |> SplitBlocks.section("## ADDED Requirements") |> SplitBlocks.blocks(),
      {{id, b}, i} <- Enum.with_index(bs),
      do: {cap, id, b, i == length(bs) - 1}

removed_ids = Enum.map(removed, &elem(&1, 1))
counts = Enum.frequencies_by(added, &elem(&1, 1))

errors =
  for {cap, id, b, last?} <- added do
    [ns | _] = String.split(id, "/")

    case get_in(living, [ns, :blocks, id]) do
      nil ->
        "#{id} (#{cap}): no living block in #{ns}"

      live ->
        if SplitBlocks.same?(live, b, last? or living[ns].last == id),
          do: nil,
          else: "#{id} (#{cap}): byte difference from the living block"
    end
  end

errors =
  errors ++
    for id <- removed_ids,
        Map.get(counts, id, 0) != 1,
        do: "#{id}: REMOVED but ADDED #{Map.get(counts, id, 0)} times"

errors =
  errors ++
    for {id, n} <- counts, n > 1, do: "#{id}: ADDED to #{n} capabilities"

errors =
  errors ++
    for id <- Map.keys(counts) -- removed_ids, do: "#{id}: ADDED but not REMOVED"

errors =
  errors ++
    for id <- keep,
        id in removed_ids or Map.has_key?(counts, id),
        do: "#{id}: moved but named by --keep"

errors = Enum.reject(errors, &is_nil/1)

case errors do
  [] ->
    IO.puts(
      "ok: #{length(added)} blocks moved byte for byte, #{length(removed)} removed, #{length(keep)} kept ids untouched"
    )

  _ ->
    Enum.each(errors, &IO.puts(:stderr, &1))
    System.halt(1)
end
