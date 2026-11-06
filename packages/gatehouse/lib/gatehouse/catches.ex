defmodule Gatehouse.Catches do
  @failed_detail 500

  @moduledoc """
  The catch ledger: one row per step a gate ran, appended to
  `gatehouse/ledger.tsv` under the checkout's common git directory, which
  every worktree shares and nothing commits (`verification/FR-078`). A
  `warned` or `skipped` row ends with what it found or why it did not look
  (`testing/FR-923`), and a `failed` row with the first
  #{@failed_detail} characters of what the step said, so a failure reads
  from the ledger alone.
  """
  @moduledoc tier: :public

  alias Gatehouse.Result

  @doc "The ledger's absolute path for the checkout at `root`, or nil outside git."
  @spec path(Path.t()) :: Path.t() | nil
  def path(root) do
    case System.cmd("git", ~w(rev-parse --git-common-dir), cd: root, stderr_to_stdout: true) do
      {dir, 0} -> Path.join([Path.expand(String.trim(dir), root), "gatehouse", "ledger.tsv"])
      _ -> nil
    end
  end

  @doc "Appends a row per result that ran; a failed write is printed and changes nothing."
  @spec record(Path.t(), String.t(), [Result.t()]) :: :ok
  def record(root, gate, results) do
    with rows when rows != "" <- rows(root, gate, results),
         path when is_binary(path) <- path(root),
         :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(path, rows, [:append]) do
      :ok
    else
      skip when skip in ["", nil] ->
        :ok

      {:error, reason} ->
        Mix.shell().error("catch ledger not written: #{:file.format_error(reason)}")
    end

    :ok
  end

  defp rows(root, gate, results) do
    time = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    head = head(root)

    for %Result{status: status} = result <- results, status != :earlier, into: "" do
      seconds = :erlang.float_to_binary(result.seconds / 1, decimals: 1)

      Enum.join([time, gate, result.step.name, status, seconds, head | detail(result)], "\t") <>
        "\n"
    end
  end

  defp detail(%Result{status: status, message: message})
       when status in [:warned, :skipped] and is_binary(message),
       do: [flat(message)]

  defp detail(%Result{status: :failed, message: message}) when is_binary(message),
    do: [String.slice(flat(message), 0, @failed_detail)]

  defp detail(_result), do: []

  defp flat(message), do: String.replace(message, ~r/\s*[\n\t]\s*/, " ")

  defp head(root) do
    case System.cmd("git", ~w(rev-parse --short HEAD), cd: root, stderr_to_stdout: true) do
      {sha, 0} -> String.trim(sha)
      _ -> ""
    end
  end
end
