defmodule Gatehouse.StepToolsTest do
  @moduledoc "`testing/FR-1106` S1 to S4: a gate names a missing tool before its first step."
  # protects: testing/FR-1106 - a due step's missing tool ends the run `environment` before any step starts
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Gates, GitFixture, Result, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024
  # A stack trace line, built so the source holds no direct call that
  # `Ops.LocalPlayGateTest` would read as one.
  @enoent "** (ErlangError) Erlang error: :enoent\n" <>
            "    (elixir 1.20.4) lib/system.ex:1185: System.cmd(" <>
            ~s|"uvx", ["ansible-lint", "ops/ansible"], [])\n|

  defmodule Gate do
    @moduledoc false
    def steps(_gate), do: Config.override(:step_tools_test_steps)
  end

  setup %{tmp_dir: dir} do
    Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    Config.put_scoped(:heavy_runs, 1)
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, dir)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})
    GitFixture.repo!(dir, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    File.write!(Path.join(dir, ".gatehouse.exs"), "[gates: Gatehouse.StepToolsTest.Gate]")

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    Config.put_scoped(:tool_path, bin)

    ran = :counters.new(1, [])
    Config.put_scoped(:step_tools_test_ran, ran)
    {:ok, dir: dir, bin: bin, ran: ran}
  end

  defp step(name, opts \\ []) do
    message = opts[:message]

    struct!(
      %Step{
        name: name,
        fix: {:edit, "x"},
        run: fn _ ->
          :counters.add(Config.override(:step_tools_test_ran), 1, 1)
          if message, do: {:error, message}, else: :ok
        end
      },
      Keyword.delete(opts, :message)
    )
  end

  defp gate_steps(steps), do: Config.put_scoped(:step_tools_test_steps, steps)

  defp tool!(bin, name) do
    File.write!(Path.join(bin, name), "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(bin, name), 0o755)
  end

  defp shell_output(acc \\ []) do
    receive do
      {:mix_shell, _kind, [text]} -> shell_output([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  @tag scenario: "testing/FR-1106/S1"
  test "no uvx on PATH ends a prepush environment in seconds, naming the tool, step and fix", %{
    dir: dir,
    ran: ran
  } do
    File.write!(Path.join(dir, "mise.toml"), "[tools]\nuv = \"0.10.9\"\n")
    gate_steps([step("compile"), step("ansible_lint", tools: ["uvx"])])

    # "In seconds" is "before any step": the counter shows no step started.
    assert catch_exit(Gates.main(:prepush, [gates: Gate], free: 40 * @gib)) == {:shutdown, 75}

    output = shell_output()

    assert output =~
             ~r/environment: tool missing on PATH: uvx, needed by ansible_lint; run `mise install`/

    assert output =~ ~r/ansible_lint\s+ENVIRONMENT/
    assert :counters.get(ran, 1) == 0
  end

  @tag scenario: "testing/FR-1106/S1"
  test "a tool no mise pin provides names the step's own fix" do
    gate_steps([step("lint", tools: ["shellcheck"], fix: {:command, "brew install shellcheck"})])

    assert catch_exit(Gates.main(:precommit, [gates: Gate], free: 40 * @gib)) == {:shutdown, 75}
    assert shell_output() =~ "shellcheck, needed by lint; run `brew install shellcheck`"
  end

  @tag scenario: "testing/FR-1106/S2"
  test "a step the diff skips needs none of its tools, and the due steps run", %{ran: ran} do
    steps = [step("format"), step("ansible_lint", tools: ["uvx"], paths: ["ops/ansible/**"])]

    results = Gates.run(steps, changed: ["lib/a.ex"])

    assert [%Result{status: :ok}, %Result{status: :unaffected}] = results
    assert :counters.get(ran, 1) == 1
  end

  @tag scenario: "testing/FR-1106/S3"
  test "an undeclared tool a failed step could not start ends ENVIRONMENT naming it" do
    [result] = Gates.run([step("ansible_lint", message: @enoent)], changed: nil)

    assert %Result{status: :environment, kind: :tool} = result
    assert result.message =~ "uvx"
  end

  @tag scenario: "testing/FR-1106/S3"
  test "the same :enoent with the executable on PATH stays FAILED", %{bin: bin} do
    tool!(bin, "uvx")

    assert [%Result{status: :failed, kind: nil}] =
             Gates.run([step("ansible_lint", message: @enoent)], changed: nil)
  end

  @tag scenario: "testing/FR-1106/S4"
  test "every declared tool present: the first step starts and no row is environment", %{
    bin: bin,
    ran: ran
  } do
    tool!(bin, "uvx")
    tool!(bin, "openspec")

    gate_steps([
      step("ansible_lint", tools: ["uvx"]),
      step("openspec.check", tools: ["openspec"])
    ])

    Gates.main(:precommit, [gates: Gate], free: 40 * @gib)

    assert :counters.get(ran, 1) == 2
    refute shell_output() =~ "ENVIRONMENT"
  end
end
