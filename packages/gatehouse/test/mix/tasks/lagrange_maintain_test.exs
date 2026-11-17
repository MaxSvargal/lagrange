defmodule Mix.Tasks.Lagrange.MaintainTest do
  @moduledoc "`mix lagrange.maintain --json` prints the summary as one JSON object (`testing/FR-302`)."
  use ExUnit.Case, async: true

  # The root the tasks find, scoped to this test in place of its working directory.
  defp in_root(dir, fun) do
    Gatehouse.Config.put_scoped(:root, dir)
    fun.()
  end

  setup %{tmp_dir: root} do
    File.write!(Path.join(root, ".gitignore"), "/_build/\n")

    File.write!(Path.join(root, ".gatehouse.exs"), """
    [
      maintain: [
        gate: "! test -f broken.txt",
        steps: [
          {"codemap", run: ["echo map > map.md"]},
          {"deps.update", run: ["echo 1 > broken.txt"]}
        ]
      ]
    ]
    """)

    for args <- [
          ["init", "-q", "-b", "main"],
          ["config", "user.email", "maintain@example.com"],
          ["config", "user.name", "Maintain"],
          ["add", "-A"],
          ["commit", "-q", "-m", "Start"]
        ],
        do: {_, 0} = System.cmd("git", args, cd: root)

    %{root: root}
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "testing/FR-302/S3"
  test "--json prints one object naming the branch, each commit and each left-out step", %{
    root: root
  } do
    in_root(root, fn -> Mix.Tasks.Lagrange.Maintain.run(["--json"]) end)

    assert_received {:mix_shell, :info, [json]}
    refute_received {:mix_shell, :info, _}
    summary = JSON.decode!(json)

    branch = "maintenance/" <> Date.to_iso8601(Date.utc_today())
    assert summary["branch"] == branch
    assert [%{"step" => "codemap", "sha" => sha}] = summary["commits"]
    assert [%{"step" => "deps.update", "reason" => reason}] = summary["failed"]
    assert reason =~ "! test -f broken.txt exited 1"

    {head, 0} = System.cmd("git", ["rev-parse", "--short", branch], cd: root)
    assert String.trim(head) == sha
  end
end
