defmodule Gatehouse.Handback.Report do
  @moduledoc """
  The lane's report a hand-back writes on every exit, a refusal and a crash
  included (`coding-loop/FR-153`): `Gatehouse.LaneReport`'s git, verdict and
  note fields and `handback`, the run's status (`ok`, `failed`, `refused`,
  `pending-heavy` or `crashed`) with its first finding, keeping the task and
  id fields with the head they were computed at.
  """

  alias Gatehouse.{LaneReport, Verdicts}

  @doc """
  Runs the hand-back `fun` for the checkout at `root` and writes the report
  of its result, or of its crash before the exception goes on.
  """
  @spec around(Path.t(), (-> {:ok, map()} | {:error, String.t()})) ::
          {:ok, map()} | {:error, String.t()}
  def around(root, fun) do
    result =
      try do
        fun.()
      rescue
        error ->
          write(root, {:error, :crashed, Exception.message(error)})
          reraise error, __STACKTRACE__
      end

    write(root, result)
    result
  end

  # The report of the hand-back at `root` that ended with `result`.
  defp write(root, result) do
    {status, finding} = status(root, result)
    at = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

    LaneReport.write(root, %{
      "handback" => %{"status" => status, "finding" => finding, "at" => at}
    })

    :ok
  end

  defp status(_root, {:ok, verdict}), do: {verdict["status"], nil}
  defp status(_root, {:error, :crashed, message}), do: {"crashed", first_line(message)}

  defp status(_root, {:error, "hand-back refused" <> _ = message}),
    do:
      {"refused",
       message |> String.split("\n", trim: true) |> Enum.map_join("; ", &String.trim/1)}

  defp status(_root, {:error, "hand-back: pending-heavy" <> _ = message}),
    do: {"pending-heavy", first_line(message)}

  defp status(root, {:error, "hand-back failed on the merged tree" <> _ = message}),
    do: {"failed", failure(root, message)}

  defp status(_root, {:error, message}),
    do: {"failed", message |> String.trim() |> String.split("\n") |> hd()}

  # The first finding of the verdict this run recorded for the head (the
  # last row of the head), else the message's first failing line.
  defp failure(root, message) do
    with {head, 0} <- System.cmd("git", ["rev-parse", "HEAD"], cd: root, stderr_to_stdout: true),
         head = String.trim(head),
         %{"failed" => [%{"step" => step, "finding" => finding} | _]} <-
           root |> Verdicts.all() |> Enum.filter(&(&1["commit"] == head)) |> List.last() do
      "#{step}: #{finding}"
    else
      _ -> first_line(message)
    end
  end

  defp first_line(out) do
    lines = out |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
    Enum.find(lines, List.first(lines, "no output"), &(&1 =~ ~r/error|warning|undefined|fail/i))
  end
end
