defmodule Gatehouse.LinesPerTask do
  @moduledoc """
  The `lib` and `test` lines a branch adds and removes per task it ticks: a
  report in the hand-back and at the start of a gate run that refuses nothing.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Base

  @doc "The line for the diff of `root` against its base, or `nil` when there is none to measure."
  @spec describe(Path.t()) :: String.t() | nil
  def describe(root) do
    ref = Base.ref(root)

    with nil <- Base.skip(root, ref),
         {:ok, fork} <- Base.fork(root, ref),
         {stat, 0} <- diff(root, ["--numstat", fork]),
         {ticks, 0} <- diff(root, ["-U0", fork, "--", "*tasks.md"]) do
      rows =
        for [_, added, removed, path] <- Regex.scan(~r/^(\d+)\t(\d+)\t(.+)$/m, stat),
            kind = Enum.find(Path.split(path), &(&1 in ["lib", "test"])),
            do: {kind, String.to_integer(added), String.to_integer(removed)}

      if rows != [], do: text(sum(rows, "lib"), sum(rows, "test"), ticked(ticks))
    else
      _no_diff -> nil
    end
  end

  # ⚠️ `-M`: a change moved into the archive ticks nothing.
  defp diff(root, args),
    do:
      System.cmd("git", ["diff", "-M", "--no-color", "--no-ext-diff" | args],
        cd: root,
        stderr_to_stdout: true
      )

  defp sum(rows, kind) do
    for {^kind, added, removed} <- rows, reduce: {0, 0} do
      {a, r} -> {a + added, r + removed}
    end
  end

  defp ticked(diff) do
    count = &length(Regex.scan(&1, diff))
    max(count.(~r/^\+\s*- \[x\]/m) - count.(~r/^-\s*- \[x\]/m), 0)
  end

  defp text({lib, lib_gone}, {test, test_gone}, tasks) do
    net = lib - lib_gone

    [
      "lib +#{lib} -#{lib_gone}, test +#{test} -#{test_gone}, ticked tasks #{tasks}",
      if(tasks > 0, do: "#{ratio(net, tasks)} lib lines per task"),
      if(net > 0, do: "#{ratio(test - test_gone, net)} test lines per lib line")
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(", ")
  end

  defp ratio(a, b), do: (a / b) |> Float.round(1) |> to_string() |> String.trim_trailing(".0")
end
