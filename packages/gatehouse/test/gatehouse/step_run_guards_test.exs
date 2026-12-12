defmodule Gatehouse.StepRunGuardsTest do
  @moduledoc "The two lane guards in one run give the verdicts of two runs (`testing/FR-2170`)."
  # protects: testing/FR-2170
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Config, StepRun}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @test_body "defmodule ATest do\n  use ExUnit.Case\n\n  test \"a\" do\n    assert A.go() == 1\n    assert A.go() > 0\n  end\nend\n"

  @faults %{
    clean: %{"lib/a.ex" => "defmodule A do\n  def go, do: 1\nend\n# lane\n"},
    readonly: %{"locked/a.txt" => "edited\n"},
    test_integrity: %{
      "test/a_test.exs" => String.replace(@test_body, "    assert A.go() > 0\n", "")
    },
    both: %{
      "locked/a.txt" => "edited\n",
      "test/a_test.exs" => String.replace(@test_body, "    assert A.go() > 0\n", "")
    }
  }

  defp lane(dir, files) do
    repo!(dir, %{
      ".gatehouse.exs" => ~s([base: "main", readonly: ["locked/**"]]\n),
      "lib/a.ex" => "defmodule A do\n  def go, do: 1\nend\n",
      "locked/a.txt" => "held\n",
      "test/a_test.exs" => @test_body
    })

    git!(dir, ["checkout", "-q", "-b", "lane/x"])
    for {rel, body} <- files, do: put!(dir, rel, body)
    commit!(dir, "lane")
  end

  defp run(argv, dir) do
    status = StepRun.main(argv, dir)
    {status, lines()}
  end

  defp lines(acc \\ []) do
    receive do
      {:mix_shell, :info, [text]} -> lines(acc ++ String.split(text, "\n"))
    after
      0 -> Enum.filter(acc, &(&1 =~ ~r/^(readonly|test_integrity): /))
    end
  end

  for {fault, files} <- @faults do
    @tag scenario: "testing/FR-2170/S1"
    @tag fault: fault
    test "testing/FR-2170/S1 one run of both guards on the #{fault} tree gives the verdicts of two runs",
         %{tmp_dir: dir} do
      Config.put_scoped(:env, %{"GATEHOUSE_ACTOR" => "agent"})
      lane(dir, unquote(Macro.escape(files)))

      {readonly, readonly_lines} = run(["readonly"], dir)
      {integrity, integrity_lines} = run(["test_integrity"], dir)
      {both, both_lines} = run(["readonly,test_integrity"], dir)

      assert both == max(readonly, integrity)
      assert both_lines == readonly_lines ++ integrity_lines

      expected =
        case unquote(fault) do
          :clean -> {0, 0}
          :readonly -> {1, 0}
          :test_integrity -> {0, 1}
          :both -> {1, 1}
        end

      assert {readonly, integrity} == expected
    end
  end

  test "a name list takes no step arguments and no --files", %{tmp_dir: dir} do
    lane(dir, %{})

    assert_raise Mix.Error, ~r/usage/, fn ->
      StepRun.main(["readonly,test_integrity", "x"], dir)
    end

    assert_raise Mix.Error, ~r/usage/, fn ->
      StepRun.main(["readonly,test_integrity", "--files", "test/a_test.exs"], dir)
    end
  end
end
