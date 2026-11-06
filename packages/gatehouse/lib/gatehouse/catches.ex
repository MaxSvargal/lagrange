defmodule Gatehouse.Catches do
  @moduledoc """
  The catch ledger: one row per step a gate ran, appended to
  `gatehouse/ledger.tsv` under the checkout's common git directory, which
  every worktree shares and nothing commits (`verification/FR-078`). A
  `warned` or `skipped` row ends with what it found or why it did not look
  (`testing/FR-923`). Each row is also a `gate_step` event, and the run a
  `gate_run` event (`Gatehouse.Events`, `verification/FR-1127`).
  """
  @moduledoc tier: :public

  alias Gatehouse.{Events, Result}

  @doc "The ledger's absolute path for the checkout at `root`, or nil outside git."
  @spec path(Path.t()) :: Path.t() | nil
  def path(root) do
    case System.cmd("git", ~w(rev-parse --git-common-dir), cd: root, stderr_to_stdout: true) do
      {dir, 0} -> Path.join([Path.expand(String.trim(dir), root), "gatehouse", "ledger.tsv"])
      _ -> nil
    end
  end

  @doc """
  Appends a row and a `gate_step` event per result that ran, and one
  `gate_run` event; a failed write is printed and changes nothing. `env:`
  the environment the events' context is read from; `seconds:` the run's
  wall time, else the sum of its steps'.
  """
  @spec record(Path.t(), String.t(), [Result.t()], keyword()) :: :ok
  def record(root, gate, results, opts \\ []) do
    write_rows(root, gate, results)
    write_events(root, gate, results, opts)
  end

  defp write_rows(root, gate, results) do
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

  defp write_events(root, gate, results, opts) do
    ran = for %Result{status: status} = result <- results, status != :earlier, do: result
    seconds = Keyword.get_lazy(opts, :seconds, fn -> Enum.sum_by(ran, & &1.seconds) end)
    opts = [source: gate] ++ Keyword.take(opts, [:env])

    steps =
      for result <- ran do
        Events.append(root, "gate_step", step_data(gate, result), opts)
      end

    failed =
      for %Result{status: status} = r <- results,
          status in [:failed, :blocked],
          do: Events.key(r.step.name)

    run =
      Events.append(
        root,
        "gate_run",
        %{
          "gate" => Events.key(gate),
          "status" => if(failed == [], do: "passed", else: "failed"),
          "seconds" => Float.round(seconds / 1, 1),
          "steps" => length(results),
          "failed" => failed
        },
        opts
      )

    case Enum.find([run | steps], &match?({:error, _}, &1)) do
      {:error, line} -> Mix.shell().error(line)
      nil -> :ok
    end

    :ok
  end

  defp step_data(gate, %Result{} = result) do
    data = %{
      "gate" => Events.key(gate),
      "step" => Events.key(result.step.name),
      "status" => Atom.to_string(result.status),
      "seconds" => Float.round(result.seconds / 1, 1)
    }

    if is_binary(result.message) and result.status in [:warned, :skipped, :failed],
      do: Map.put(data, "signature", Events.signature(result.message)),
      else: data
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
       do: [String.replace(message, ~r/\s*[\n\t]\s*/, " ")]

  defp detail(_result), do: []

  defp head(root) do
    case System.cmd("git", ~w(rev-parse --short HEAD), cd: root, stderr_to_stdout: true) do
      {sha, 0} -> String.trim(sha)
      _ -> ""
    end
  end
end
