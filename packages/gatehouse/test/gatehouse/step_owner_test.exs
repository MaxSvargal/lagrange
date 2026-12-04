defmodule Gatehouse.StepOwnerTest do
  @moduledoc "`gates/FR-035`: a step's red names who clears it, and the memory hold's red is a JSON line owned by a person."
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture, Step}
  alias Mix.Tasks.Gatehouse.Run

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mib 1024 * 1024

  defmodule Gate do
    @moduledoc false
    def steps(_gate), do: Config.override(:step_owner_test_steps)

    def wrap(_gate, run) do
      peaks = Config.override(:step_owner_test_peaks) || %{}
      for result <- run.(), do: %{result | peak: Map.get(peaks, result.step.name, 0)}
    end
  end

  setup %{tmp_dir: dir} do
    Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    Config.put_scoped(:root, dir)
    Config.put_scoped(:disk_floor_env, :unset)
    GitFixture.repo!(dir, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      ~s([gates: Gatehouse.StepOwnerTest.Gate, memory: [baseline: "memory.tsv"]])
    )

    File.write!(Path.join(dir, "memory.tsv"), "registries\t17\n")
    :ok
  end

  defp steps(list) do
    Config.put_scoped(
      :step_owner_test_steps,
      for {name, fix, outcome} <- list do
        %Step{name: name, fix: fix, run: fn _ -> outcome end}
      end
    )
  end

  defp run_json do
    assert_raise Mix.Error, fn -> Run.run(["precommit", "--json"]) end
    output = shell_output()

    rows =
      for line <- String.split(output, "\n"),
          {:ok, %{"name" => _} = row} <- [JSON.decode(line)],
          do: row

    {rows, output}
  end

  defp last(rows, name), do: rows |> Enum.filter(&(&1["name"] == name)) |> List.last()

  defp shell_output(acc \\ []) do
    receive do
      {:mix_shell, _kind, [text]} -> shell_output([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  @tag scenario: "gates/FR-035/S1"
  test "the memory hold prints its red as a JSON line owned by a person" do
    runs = :atomics.new(1, [])

    grows = fn _ ->
      if :atomics.add_get(runs, 1, 1) > 1, do: Enum.sum(Enum.to_list(1..10_000_000))
      :ok
    end

    Config.put_scoped(:step_owner_test_steps, [
      %Step{name: "registries", fix: {:edit, "the registry above"}, run: grows}
    ])

    Config.put_scoped(:step_owner_test_peaks, %{"registries" => 197 * @mib})

    {rows, output} = run_json()

    assert output =~ "registries: over its memory bound; running it once alone"

    assert %{"status" => "failed", "owner" => "person", "fix" => fix, "findings" => findings} =
             last(rows, "registries")

    assert fix =~ "mix gatehouse.memory --write"
    message = Enum.map_join(findings, "\n", & &1["message"])
    assert message =~ "197 MB"
    assert message =~ "17 MB"
    assert message =~ "run alone it peaked at"
  end

  @tag scenario: "gates/FR-035/S2"
  test "a failed step whose fix is an edit is owned by the agent" do
    steps([{"lint", {:edit, "the file above"}, {:error, "lib/a.ex:1: bad"}}])

    {rows, _output} = run_json()

    assert %{"status" => "failed", "owner" => "agent"} = last(rows, "lint")
  end

  @tag scenario: "gates/FR-035/S3"
  test "a failed step that declares a person's command is owned by the person" do
    steps([{"accept", {:person, "mix x --accept"}, {:error, "over its bound"}}])

    {rows, output} = run_json()

    assert %{"status" => "failed", "owner" => "person", "fix" => fix} = last(rows, "accept")
    assert fix == "a person runs `mix x --accept`"
    assert output =~ ~r/accept\s+FAILED.*a person runs `mix x --accept`/
  end
end
