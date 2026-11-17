defmodule Gatehouse.StepLogs do
  @moduledoc """
  The error text of the steps that failed in a prepush (`testing/FR-1322`,
  `testing/FR-1323`): bounded for the summary, kept whole in
  `_build/gatehouse/prepush-steps/<run id>/<step>.log`, the newest 20 runs.
  """

  @lines 20
  @keep 20

  @doc "`{shown, left_out}`: the first #{@lines} lines of `text` and how many lines it has beyond them."
  @spec bound(String.t()) :: {[String.t()], non_neg_integer()}
  def bound(text) do
    lines = String.split(text, "\n", trim: true)
    {Enum.take(lines, @lines), max(length(lines) - @lines, 0)}
  end

  @doc """
  Writes one file per failed step that has error text under `run_id` and
  prunes the oldest runs; `%{step name => path}`. Passed steps write nothing.
  """
  @spec write(Path.t(), String.t(), [Gatehouse.Result.t()]) :: %{String.t() => Path.t()}
  def write(root, run_id, results) do
    failed = for %{status: :failed, message: text} = r <- results, is_binary(text), do: r

    if failed == [] do
      %{}
    else
      dir = Path.join(root(root), run_id)
      File.mkdir_p!(dir)

      paths =
        for %{step: %{name: name}, message: text} <- failed, into: %{} do
          path = Path.join(dir, file_name(name) <> ".log")
          File.write!(path, text <> "\n")
          {name, path}
        end

      prune(root(root))
      paths
    end
  end

  @doc "A run id that sorts by time."
  @spec run_id() :: String.t()
  def run_id, do: "#{System.os_time(:millisecond)}-#{System.pid()}"

  defp root(root), do: Path.join([root, "_build", "gatehouse", "prepush-steps"])

  defp file_name(name), do: String.replace(name, ~r/[^A-Za-z0-9._-]+/, "_")

  defp prune(dir) do
    dir
    |> File.ls!()
    |> Enum.sort(:desc)
    |> Enum.drop(@keep)
    |> Enum.each(&File.rm_rf(Path.join(dir, &1)))
  end
end
