defmodule Gatehouse.StepRunTest do
  use ExUnit.Case, async: true
  # guards: Gatehouse.StepRun

  alias Gatehouse.{Finding, Step, StepRun}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

  defmodule Shared do
    def steps(_) do
      caller = self()
      signal = fn name -> fn _ -> send(caller, {:ran, name}) end end

      [
        %Step{name: "compile", run: signal.("compile"), fix: nil},
        %Step{name: "first", run: signal.("first"), needs: ["compile"], fix: nil},
        %Step{name: "second", run: signal.("second"), needs: ["compile", "first"], fix: nil},
        %Step{name: "third", run: signal.("third"), needs: ["compile"], fix: nil},
        %Step{
          name: "bad",
          run: fn args ->
            signal.("bad").(args)
            Mix.raise("failed")
          end,
          fix: nil
        },
        %Step{name: "left", run: signal.("left"), needs: ["bad"], fix: nil},
        %Step{name: "right", run: signal.("right"), needs: ["bad"], fix: nil}
      ]
    end
  end

  test "shared prerequisites run once per invocation, including a named prerequisite", %{
    tmp_dir: dir
  } do
    project(dir, "[gates: #{inspect(Shared)}]")

    for _ <- 1..2 do
      assert StepRun.main(["first,second,third"], dir) == 0
      for name <- ~w(compile first second third), do: assert_received({:ran, ^name})
      refute_received {:ran, _}
    end
  end

  test "one failed prerequisite blocks both dependants and still reports each", %{tmp_dir: dir} do
    project(dir, "[gates: #{inspect(Shared)}]")

    output =
      ExUnit.CaptureIO.capture_io(fn ->
        assert StepRun.main(["left,right,third", "--format", "json"], dir) == 1
      end)

    [left, right, third] = output |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
    assert [left["step"], right["step"], third["step"]] == ~w(left right third)
    for row <- [left, right], do: assert(hd(row["findings"])["message"] =~ "bad failed")
    assert_received {:ran, "bad"}
    assert_received {:ran, "third"}
    refute_received {:ran, "bad"}
    refute_received {:ran, "left"}
    refute_received {:ran, "right"}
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

  defp json(run) do
    stdout = ExUnit.CaptureIO.capture_io(fn -> send(self(), {:status, run.()}) end)
    assert_received {:status, status}
    {status, JSON.decode!(stdout)}
  end

  defp printed(last \\ nil) do
    receive do
      {:mix_shell, :info, [line]} -> printed(line)
    after
      0 -> last
    end
  end

  describe "the exit contract" do
    @tag subject: "verification/FR-082/S1"
    test "a reported finding exits zero and prints blocks: false", %{tmp_dir: dir} do
      keyword(dir)

      assert {0,
              %{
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
              }} = json(fn -> StepRun.main(["reported", "--format", "json"], dir) end)
    end

    @tag subject: "verification/FR-082/S2"
    test "a blocking finding exits non-zero and prints its fix", %{tmp_dir: dir} do
      keyword(dir)

      assert StepRun.main(["blocking"], dir) == 1
      text = printed()
      assert text =~ "blocking: blocked"
      assert text =~ "lib/b.ex:7: ban: no halts"
      assert text =~ "fix: edit each file:line above"
    end

    test "the JSON of a blocking finding says it blocks", %{tmp_dir: dir} do
      keyword(dir)

      assert {1, %{"status" => "blocked", "findings" => [%{"blocks" => true}]}} =
               json(fn -> StepRun.main(["blocking", "--format", "json"], dir) end)
    end
  end

  test "an advising check with one blocking finding blocks on that finding", %{tmp_dir: dir} do
    keyword(dir)

    assert {1,
            %{
              "findings" => [
                %{"rule" => "a", "blocks" => false},
                %{"rule" => "b", "blocks" => true}
              ]
            }} = json(fn -> StepRun.main(["one_blocks", "--format", "json"], dir) end)
  end

  test "a clean check passes with no findings", %{tmp_dir: dir} do
    keyword(dir)

    assert {0, %{"status" => "passed", "findings" => []}} =
             json(fn -> StepRun.main(["clean", "--format", "json"], dir) end)
  end

  test "a failed step that is no check is one blocking finding with the step's fix", %{
    tmp_dir: dir
  } do
    project(dir, "[gates: #{inspect(Gate)}]")

    assert {1,
            %{
              "findings" => [
                %{"rule" => "broken", "message" => "broken at lib/c.ex", "fix" => fix}
              ]
            }} =
             json(fn -> StepRun.main(["broken", "--format", "json"], dir) end)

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

  # testing/FR-1033: the plugin's commit hook runs `readonly` and
  # `test_integrity` before each agent commit, in projects whose gates
  # run them inside another step or not at all.
  test "a guard step no gate lists runs as the step Gatehouse ships", %{tmp_dir: dir} do
    keyword(dir)

    for args <- [
          ~w(init -q -b main),
          ~w(add -A),
          ~w(-c user.name=t -c user.email=t@t commit -qm base)
        ] do
      {_, 0} = System.cmd("git", args, cd: dir)
    end

    for name <- ["readonly", "test_integrity"] do
      assert {name, StepRun.main([name], dir)} == {name, 0}
      assert printed() =~ name
    end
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
        assert {0, %{"status" => "passed"}} =
                 json(fn -> StepRun.main(["noisy", "--format", "json"], dir) end)
      end)

    assert stderr =~ "chatter"
  end
end
