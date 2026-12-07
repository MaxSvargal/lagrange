# protects: testing/FR-1039/S1 - the gate table is produced from the gates, so lanes adding steps never conflict in docs
defmodule Gatehouse.BriefTablesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Brief, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp config(steps) do
    """
    [
      gates: [
        precommit: [
    #{Enum.map_join(steps, "\n", &"      #{inspect(&1)},")}
        ]
      ],
      table: "docs/agents/gates.md"
    ]
    """
  end

  defp brief(argv, root) do
    Brief.main(argv, root)
    assert_received {:mix_shell, :info, [text]}
    text
  end

  @tag scenario: "testing/FR-1039/S1"
  test "two lanes that each add a step merge with no conflict in docs, and the brief prints both",
       %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{
      ".gatehouse.exs" => config([:format, :quarantine, :graph]),
      "docs/agents/gates.md" => "# Gates\n\n`mix gatehouse.brief --gates` prints the table.\n"
    })

    GitFixture.git!(dir, ["checkout", "-q", "-b", "a"])
    GitFixture.put!(dir, ".gatehouse.exs", config([:format, :doc_rules, :quarantine, :graph]))
    GitFixture.commit!(dir, "add doc_rules")

    GitFixture.git!(dir, ["checkout", "-q", "-b", "b", "main"])
    GitFixture.put!(dir, ".gatehouse.exs", config([:format, :quarantine, :graph, :complexity]))
    GitFixture.commit!(dir, "add complexity")

    GitFixture.git!(dir, ["checkout", "-q", "main"])
    GitFixture.git!(dir, ["merge", "-q", "--no-edit", "a"])

    assert {_, 0} =
             System.cmd("git", ["merge", "-q", "--no-edit", "b"], cd: dir, stderr_to_stdout: true)

    assert GitFixture.git!(dir, ["diff", "--name-only", "HEAD~2", "--", "docs/agents"]) == ""

    table = brief(["--gates"], dir)
    assert table =~ "| `doc_rules` |"
    assert table =~ "| `complexity` |"
    assert table =~ "| `format` |"
  end

  @tag scenario: "coding-loop/FR-612"
  test "the gate brief names the claim command of githooks", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{
      ".gatehouse.exs" =>
        ~s([gates: [precommit: [:format]], githooks: [claim: "mix lagrange.loop claim --auto"], table: "docs/agents/gates.md"]),
      "docs/agents/gates.md" => "# Gates\n"
    })

    assert brief(["--gates"], dir) =~ "mix lagrange.loop claim --auto"
  end

  test "the codemap brief prints the package rows", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{
      ".gatehouse.exs" => ~s([codemap: [doc: "docs/codemap.md", packages: "packages/*"]]),
      "packages/kit/mix.exs" =>
        ~s(defmodule Kit.MixProject do\n  def project, do: [app: :kit, description: "A kit. More."]\nend\n),
      "docs/codemap.md" => "# Codemap\n"
    })

    assert brief(["--codemap"], dir) =~ "| `kit` |  | A kit. |"
    assert File.read!(Path.join(dir, "docs/codemap.md")) == "# Codemap\n"
  end
end
