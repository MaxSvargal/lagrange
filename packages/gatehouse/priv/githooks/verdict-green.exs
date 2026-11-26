# testing/FR-1344, testing/FR-1217: exits 0 when the last `precommit` row
# of the verdict record RECORD on tree TREE has status `ok`, else 1. The
# pre-commit hook runs it after the gate VM exits 0, so a VM that stopped on
# SIGTERM (the BEAM's default handler exits 0) or ended before recording
# passes no commit. It loads no Mix project.
[record, tree] = System.argv()

rows =
  case File.read(record) do
    {:ok, text} ->
      for line <- String.split(text, "\n", trim: true),
          {:ok, %{"tree" => ^tree, "gate" => "precommit"} = row} <- [JSON.decode(line)],
          do: row

    {:error, _} ->
      []
  end

case List.last(rows) do
  %{"status" => "ok"} -> System.halt(0)
  _ -> System.halt(1)
end
