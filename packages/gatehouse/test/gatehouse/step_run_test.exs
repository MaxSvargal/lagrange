defmodule Gatehouse.StepRunTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Finding, Step, StepRun}

  @moduletag :tmp_dir

  defmodule Reported do
    @moduledoc "Advice only."
    @behaviour Gatehouse.Check
    def blocking?, do: false

    def findings(_root),
      do: [%Finding{rule: "style", file: "lib/a.ex", line: 3, message: "shorter, please"}]
  end

  defmodule Blocking do
    @moduledoc "Blocks."
    @behaviour Gatehouse.Check

    def findings(_root),
      do: [%Finding{rule: "ban", file: "lib/b.ex", line: 7, message: "no halts"}]
  end

  defmodule OneBlocks do
    @moduledoc "Advises, with one blocking finding."
    @behaviour Gatehouse.Check
    def blocking?, do: false

    def findings(_root) do
      [
        %Finding{rule: "a", file: "a", message: "advice"},
        %Finding{rule: "b", file: "b", message: "must", blocking: true}
      ]
    end
  end

  defmodule Clean do
    @moduledoc "Nothing."
    @behaviour Gatehouse.Check
    def findings(_root), do: []
  end

  defmodule Gate do
    @behaviour Gatehouse.Gate
    def steps(:second), do: [step("late", fn _ -> :ok end), step("broken", &broken/1)]

    def steps(_gate) do
      [
        step("first", fn _ -> {:error, "first broke"} end),
        %{step("after_first", fn _ -> :ok end) | needs: ["first"]}
      ]
    end

    def tables, do: [{:precommit, :steps, "precommit"}, {:second, :steps, "second"}]

    defp broken(_argv), do: Mix.raise("broken at lib/c.ex")
    defp step(name, run), do: %Step{name: name, run: run, fix: {:run, "mix fix-#{name}"}}
  end

  defp project(dir, gates), do: File.write!(Path.join(dir, ".gatehouse.exs"), gates)

  defp keyword(dir) do
    project(dir, """
    [gates: [
      precommit: [
        {:reported, #{inspect(Reported)}},
        {:blocking, #{inspect(Blocking)}},
        {:one_blocks, #{inspect(OneBlocks)}},
        {:clean, #{inspect(Clean)}}
      ]
    ]]
    """)
  end

  defp printed(last \\ nil) do
    receive do
      {:mix_shell, :info, [line]} -> printed(line)
    after
      0 -> last
    end
  end

  describe "verification/FR-082" do
    @tag scenario: "verification/FR-082/S1"
    test "a reported finding exits zero and prints blocks: false", %{tmp_dir: dir} do
      keyword(dir)

      assert StepRun.main(["reported", "--format", "json"], dir) == 0

      assert %{
               "step" => "reported",
               "status" => "reported",
               "findings" => [
                 %{
                   "rule" => "style",
                   "file" => "lib/a.ex",
                   "line" => 3,
                   "message" => "shorter, please",
                   "fix" => "edit each file:line above",
                   "blocks" => false
                 }
               ]
             } = JSON.decode!(printed())
    end

    @tag scenario: "verification/FR-082/S2"
    test "a blocking finding exits non-zero and prints its fix", %{tmp_dir: dir} do
      keyword(dir)

      assert StepRun.main(["blocking"], dir) == 1
      text = printed()
      assert text =~ "blocking: blocked"
      assert text =~ "lib/b.ex:7: ban: no halts"
      assert text =~ "fix: edit each file:line above"
    end

    @tag scenario: "verification/FR-082/S2"
    test "the JSON of a blocking finding says it blocks", %{tmp_dir: dir} do
      keyword(dir)

      assert StepRun.main(["blocking", "--format", "json"], dir) == 1

      assert %{"status" => "blocked", "findings" => [%{"blocks" => true}]} =
               JSON.decode!(printed())
    end
  end

  test "an advising check with one blocking finding blocks on that finding", %{tmp_dir: dir} do
    keyword(dir)

    assert StepRun.main(["one_blocks", "--format", "json"], dir) == 1

    assert [%{"rule" => "a", "blocks" => false}, %{"rule" => "b", "blocks" => true}] =
             JSON.decode!(printed())["findings"]
  end

  test "a clean check passes with no findings", %{tmp_dir: dir} do
    keyword(dir)

    assert StepRun.main(["clean", "--format", "json"], dir) == 0
    assert %{"status" => "passed", "findings" => []} = JSON.decode!(printed())
  end

  test "a failed step that is no check is one blocking finding with the step's fix", %{
    tmp_dir: dir
  } do
    project(dir, "[gates: #{inspect(Gate)}]")

    assert StepRun.main(["broken", "--format", "json"], dir) == 1

    assert [%{"rule" => "broken", "message" => "broken at lib/c.ex", "fix" => fix}] =
             JSON.decode!(printed())["findings"]

    assert fix == "run `mix fix-broken`"
  end

  test "a step whose prerequisite fails is skipped naming it", %{tmp_dir: dir} do
    project(dir, "[gates: #{inspect(Gate)}]")

    assert StepRun.main(["after_first"], dir) == 1
    assert printed() =~ "skipped: first failed"
  end

  test "an unknown step lists the steps; a bad format prints the usage", %{tmp_dir: dir} do
    keyword(dir)

    assert_raise Mix.Error, ~r/no step "nope".*reported, blocking/, fn ->
      StepRun.main(["nope"], dir)
    end

    assert_raise Mix.Error, ~r/usage/, fn -> StepRun.main(["clean", "--format", "xml"], dir) end
  end

  test "JSON keeps what the step itself prints off stdout", %{tmp_dir: dir} do
    defmodule Noisy do
      @moduledoc "Prints as it runs."
      @behaviour Gatehouse.Check
      def findings(_root) do
        IO.puts("chatter")
        []
      end
    end

    project(dir, "[gates: [precommit: [{:noisy, #{inspect(Noisy)}}]]]")

    stderr =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        assert StepRun.main(["noisy", "--format", "json"], dir) == 0
      end)

    assert stderr =~ "chatter"
    assert %{"status" => "passed"} = JSON.decode!(printed())
  end
end
