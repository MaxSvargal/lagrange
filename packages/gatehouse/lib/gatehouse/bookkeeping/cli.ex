defmodule Gatehouse.Bookkeeping.CLI do
  @moduledoc """
  git's `bookkeeping` merge driver, `%O %A %B %P %L`: writes the merge over
  `%A` and returns 0, or 1 when a row is left in conflict. A file it cannot
  read as rows gets git's own text merge.
  """
  @moduledoc tier: :public

  @doc "Runs the driver on `argv` and returns its exit status."
  def run([base, ours, theirs, path | rest]) do
    marker = with [size | _] <- rest, {n, ""} <- Integer.parse(size), do: n, else: (_ -> 7)

    try do
      Gatehouse.Bookkeeping.merge_files(base, ours, theirs, path, marker)
    rescue
      error ->
        IO.puts(:stderr, "bookkeeping merge of #{path}: #{Exception.message(error)}; text merge")
        labels = ["-L", "ours", "-L", "base", "-L", "theirs"]
        args = ["merge-file", "--marker-size=#{marker}" | labels] ++ [ours, base, theirs]
        {_, code} = System.cmd("git", args)
        if code == 0, do: 0, else: 1
    end
  end

  @doc "Runs the driver on `argv` and halts with its status."
  def main(argv), do: argv |> run() |> System.halt()
end
