# git's `bookkeeping` merge driver for `*.ceiling` and `ops/baselines/*.tsv`
# (`verification/FR-050`), registered by `mix setup`:
#
#     elixir ops/scripts/bookkeeping_merge.exs %O %A %B %P %L
#
# Writes the merge over %A and exits 0, or 1 when a row is left in conflict.
# A file it cannot read as rows gets git's own text merge. It loads the
# compiled gatehouse ebin and never runs `mix`: a merge can stop with
# conflicted sources that cannot compile.

root = Path.expand("../..", __DIR__)

ebin =
  Enum.find(
    for(env <- ~w(test dev), do: Path.join(root, "_build/#{env}/lib/gatehouse/ebin")),
    &File.dir?/1
  )

if ebin do
  Code.prepend_path(ebin)
  Gatehouse.Bookkeeping.CLI.main(System.argv())
else
  [base, ours, theirs, path | rest] = System.argv()
  marker = with [size | _] <- rest, {n, ""} <- Integer.parse(size), do: n, else: (_ -> 7)
  IO.puts(:stderr, "bookkeeping merge of #{path}: gatehouse is not built; text merge")
  labels = ["-L", "ours", "-L", "base", "-L", "theirs"]
  args = ["merge-file", "--marker-size=#{marker}" | labels] ++ [ours, base, theirs]
  {_, code} = System.cmd("git", args)
  System.halt(if code == 0, do: 0, else: 1)
end
