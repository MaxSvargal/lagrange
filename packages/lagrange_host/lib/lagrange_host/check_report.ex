defmodule LagrangeHost.CheckReport do
  @moduledoc """
  What a `mix host.converge --check` proved, read from the lines the `lagrange_check` callback
  wrote (`deployment/FR-197`, `deployment/FR-198`). A line names a task or a variable and holds
  no value.
  """
  @moduledoc tier: :internal

  alias LagrangeHost.Report

  @next "mix host.converge --check"
  @wins %{
    "file" => "the secret file wins over the value in the env",
    "generated" =>
      "no secret file; a converge generates one, which wins over the value in the env",
    "template" => "the template wins over the value in the env",
    "dropped" => "the template writes no line for it; a converge removes it"
  }

  @doc "A path for one run's report; the callback creates the file."
  @spec path() :: Path.t()
  def path do
    Path.join(
      System.tmp_dir!(),
      "lagrange-check-#{System.pid()}-#{System.unique_integer([:positive])}"
    )
  end

  @doc "The items of the report at `path`, which it removes. A run that wrote none has none."
  @spec items(Path.t() | nil) :: [Report.item()]
  def items(nil), do: []

  def items(path) do
    case File.read(path) do
      {:ok, text} ->
        File.rm(path)
        text |> String.split("\n", trim: true) |> Enum.flat_map(&(&1 |> JSON.decode!() |> line()))

      {:error, :enoent} ->
        []
    end
  end

  defp line(%{"kind" => "task", "verdict" => "unproven"} = task) do
    [
      Report.item(
        "warn",
        "unproven:#{task["role"]}",
        "#{task["task"]} on #{task["host"]}; a task before it did not really run"
      )
    ]
  end

  defp line(%{"kind" => "task", "verdict" => verdict} = task) do
    [
      Report.item(
        "fail",
        "#{verdict}:#{task["role"]}",
        "#{task["task"]} on #{task["host"]}",
        @next
      )
    ]
  end

  defp line(%{"kind" => "env", "changes" => changes, "product" => product}) do
    Enum.map(changes, &change(&1, product))
  end

  defp change(%{"wins" => "conflict", "name" => name, "held" => held}, product) do
    Report.item(
      "fail",
      "env:#{name}",
      "#{product}: #{Enum.join(held, " and ")} hold different values; make them equal or delete the stale line",
      @next
    )
  end

  defp change(%{"wins" => wins, "name" => name}, product) do
    Report.item("warn", "env:#{name}", "#{product}: #{Map.fetch!(@wins, wins)}")
  end
end
