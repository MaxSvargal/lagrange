# git's `bookkeeping` merge driver for `*.ceiling` and `ops/baselines/*.tsv`
# (`verification/FR-050`), registered by `mix setup`:
#
#     elixir ops/scripts/bookkeeping_merge.exs %O %A %B %P %L
#
# Writes the merge over %A and exits 0, or 1 when a row is left in conflict.
# A file it cannot read as rows gets git's own text merge.

[base, ours, theirs, path | rest] = System.argv()
marker = with [size | _] <- rest, {n, ""} <- Integer.parse(size), do: n, else: (_ -> 7)

status =
  try do
    Code.require_file("../lib/bookkeeping.ex", __DIR__)
    Ops.Bookkeeping.merge_files(base, ours, theirs, path, marker)
  rescue
    error ->
      IO.puts(:stderr, "bookkeeping merge of #{path}: #{Exception.message(error)}; text merge")
      labels = ["-L", "ours", "-L", "base", "-L", "theirs"]
      args = ["merge-file", "--marker-size=#{marker}" | labels] ++ [ours, base, theirs]
      {_, code} = System.cmd("git", args)
      if code == 0, do: 0, else: 1
  end

System.halt(status)
