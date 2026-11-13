# git's `tasks` merge driver for `tasks.md` (`coding-loop/FR-358`), registered
# by `mix gatehouse.merge_driver` and the root `mix setup`. Writes the merge over
# %A and exits 0, or 1 when a conflict is left marked. It loads the compiled
# gatehouse and never runs `mix`, since conflicted sources may not compile;
# without a build it falls back to git's text merge.

ebin =
  Enum.find(
    for(env <- ~w(test dev), do: Path.expand("_build/#{env}/lib/gatehouse/ebin")),
    &File.dir?/1
  )

if ebin, do: Code.prepend_path(ebin)

if Code.ensure_loaded?(Gatehouse.MergeDrivers) do
  System.halt(Gatehouse.MergeDrivers.main(System.argv()))
else
  [base, ours, theirs, path | rest] = System.argv()
  marker = with [size | _] <- rest, {n, ""} <- Integer.parse(size), do: n, else: (_ -> 7)
  IO.puts(:stderr, "tasks merge of #{path}: gatehouse is not built; text merge")
  labels = ["-L", "ours", "-L", "base", "-L", "theirs"]
  args = ["merge-file", "--marker-size=#{marker}" | labels] ++ [ours, base, theirs]
  {_, code} = System.cmd("git", args)
  System.halt(if code == 0, do: 0, else: 1)
end
