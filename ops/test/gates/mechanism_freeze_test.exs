# protects: verification/FR-1338 an agent's new step field, gate environment variable or baseline file fails unless the range names its owner change
defmodule Ops.Gates.MechanismFreezeTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../../..", __DIR__)
  @step "packages/gatehouse/lib/gatehouse/step.ex"
  @gates "packages/gatehouse/lib/gatehouse/gates.ex"
  @owners ["declare-gatehouse-settings-in-one-schema", "rebuild-the-gates-on-one-check-kernel"]

  defp git!(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args],
        cd: dir,
        env: [{"GATEHOUSE_ACTOR", "agent"}],
        stderr_to_stdout: true
      )

    out
  end

  defp put!(dir, path, body) do
    path = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp repo!(dir) do
    git!(dir, ~w(init -q -b main))
    put!(dir, @step, File.read!(Path.join(@root, @step)))
    put!(dir, "ops/baselines/old.tsv", "a\n")

    put!(dir, "packages/gatehouse/lib/gatehouse/actor.ex", """
    defmodule Actor do
      def current, do: System.get_env("GATEHOUSE_ACTOR")
    end
    """)

    put!(dir, @gates, "defmodule Gates do\n  def list, do: []\nend\n")
    git!(dir, ~w(add -A))
    git!(dir, ~w(commit -q --no-verify -m base))
    git!(dir, ~w(checkout -q -b work))
  end

  defp commit!(dir, message) do
    git!(dir, ~w(add -A))
    git!(dir, ["commit", "-q", "--no-verify", "-m", message])
  end

  defp read_env!(dir, name) do
    put!(dir, @gates, """
    defmodule Gates do
      def list, do: []
      def knob, do: System.get_env("#{name}")
    end
    """)
  end

  defp freeze(dir),
    do: Ops.MechanismFreeze.run(dir, actor: :agent, base: "main", owners: @owners)

  @tag scenario: "verification/FR-1338/S1"
  test "a new environment switch outside the owners fails", %{tmp_dir: dir} do
    repo!(dir)
    read_env!(dir, "GATEHOUSE_NEW_KNOB")
    commit!(dir, "Add a knob")

    assert {:error, text} = freeze(dir)
    assert text =~ @gates
    assert text =~ "GATEHOUSE_NEW_KNOB"
    for owner <- @owners, do: assert(text =~ owner)
  end

  @tag scenario: "verification/FR-1338/S2"
  test "the owner change may add it", %{tmp_dir: dir} do
    repo!(dir)
    read_env!(dir, "GATEHOUSE_NEW_KNOB")
    commit!(dir, "Add a knob\n\nChange: declare-gatehouse-settings-in-one-schema\n")

    assert freeze(dir) == :ok
  end

  @tag scenario: "verification/FR-1338/S3"
  test "a new step field or baseline file fails", %{tmp_dir: dir} do
    repo!(dir)
    source = File.read!(Path.join(dir, @step))

    put!(
      dir,
      @step,
      String.replace(source, "    args: [],\n", "    args: [],\n    budget: nil,\n",
        global: false
      )
    )

    put!(dir, "ops/baselines/new.tsv", "b\n")
    commit!(dir, "Add a field and a baseline")

    assert {:error, text} = freeze(dir)
    lines = text |> String.split("\n", trim: true) |> tl()
    assert length(lines) == 2, text
    assert Enum.any?(lines, &(&1 =~ "#{@step}: the step struct gains the field `budget`"))
    assert Enum.any?(lines, &(&1 =~ "ops/baselines/new.tsv: a new baseline file"))
  end

  @tag scenario: "verification/FR-1338/S4"
  test "an existing variable read in a new place passes", %{tmp_dir: dir} do
    repo!(dir)
    read_env!(dir, "GATEHOUSE_ACTOR")
    commit!(dir, "Read the actor")

    assert freeze(dir) == :ok
  end

  test "a person's finding is reported, not blocking", %{tmp_dir: dir} do
    repo!(dir)
    read_env!(dir, "GATEHOUSE_NEW_KNOB")
    commit!(dir, "Add a knob")

    assert {:warned, text} =
             Ops.MechanismFreeze.run(dir, actor: :person, base: "main", owners: @owners)

    assert text =~ "GATEHOUSE_NEW_KNOB"
  end
end
