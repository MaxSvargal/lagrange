defmodule Ops.ReplayKeysTest do
  @moduledoc "A change to code a role macro injects names the replay keys it moves (`engine/FR-605`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @macro "packages/lagrange_engine/lib/lagrange/engine/roles/method.ex"
  @changelog "packages/lagrange_engine/CHANGELOG.md"

  defp source(body, helper \\ "1") do
    """
    defmodule Lagrange.Engine.Roles.Method do
      defmacro __using__(_opts) do
        quote do
          def injected, do: #{body}
        end
      end

      def helper, do: #{helper}
    end
    """
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp lane!(dir) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @macro, source(":a"))
    put!(dir, @changelog, "# Changelog\n\n## Unreleased\n\n- Older line.\n")
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    git!(dir, ["checkout", "-q", "-b", "work"])
    dir
  end

  @tag scenario: "engine/FR-605/S1"
  test "an agent's change inside a quote of __using__ blocks and names the fix", %{tmp_dir: dir} do
    lane!(dir)
    put!(dir, @macro, source(":b"))

    assert {:error, text} = Ops.ReplayKeys.run(dir, actor: :agent)
    assert text =~ @macro
    assert text =~ "Lagrange.Engine.Roles.Method"
    assert text =~ "Replay keys move for roles that use `Lagrange.Engine.Roles.Method`"
    assert text =~ "mix fix --golden"
  end

  @tag scenario: "engine/FR-605/S1"
  test "a person's change is reported", %{tmp_dir: dir} do
    lane!(dir)
    put!(dir, @macro, source(":b"))

    assert {:warned, text} = Ops.ReplayKeys.run(dir, actor: :person)
    assert text =~ @macro
  end

  @tag scenario: "engine/FR-605/S2"
  test "a CHANGELOG line naming replay keys clears it", %{tmp_dir: dir} do
    lane!(dir)
    put!(dir, @macro, source(":b"))

    put!(
      dir,
      @changelog,
      "# Changelog\n\n## Unreleased\n\n- Replay keys move for roles that use `Lagrange.Engine.Roles.Method`; re-record with `mix fix --golden`.\n- Older line.\n"
    )

    assert Ops.ReplayKeys.run(dir, actor: :agent) == :ok
  end

  @tag scenario: "engine/FR-605/S3"
  test "code outside a quote, and formatting inside one, move no key", %{tmp_dir: dir} do
    lane!(dir)
    put!(dir, @macro, source(":a", "2"))
    assert Ops.ReplayKeys.run(dir, actor: :agent) == :ok

    put!(
      dir,
      @macro,
      String.replace(
        source(":a"),
        "def injected, do: :a",
        "# note\n      def injected,\n        do: :a"
      )
    )

    assert Ops.ReplayKeys.run(dir, actor: :agent) == :ok
  end

  test "on the base branch the step is skipped", %{tmp_dir: dir} do
    lane!(dir)
    git!(dir, ["checkout", "-q", "main"])
    assert {:skipped, _} = Ops.ReplayKeys.run(dir, actor: :agent)
  end
end
