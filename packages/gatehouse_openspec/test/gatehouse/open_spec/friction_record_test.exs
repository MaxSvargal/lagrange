defmodule Gatehouse.OpenSpec.FrictionRecordTest do
  # protects: the refusals of approve, status, ids and the plugin's precommit hook each append a friction row with a key and no refused text (verification/FR-1106)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  @moduletag :tmp_dir

  @package Path.expand("../../..", __DIR__)

  defp added(id), do: "## ADDED Requirements\n\n### Requirement: `#{id}` a thing\n"

  defp ledger_rows(root) do
    case File.read(Path.join(root, ".git/gatehouse/friction.tsv")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&String.split(&1, "\t"))
      {:error, :enoent} -> []
    end
  end

  # Runs each task in one VM from the fixture, as `mix` would, and says
  # which refused.
  defp run_tasks(root, tasks) do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|for {t, a} <- #{inspect(tasks)} do | <>
        ~s|try do Mix.Task.rerun(t, a); IO.puts("passed " <> t) | <>
        ~s|rescue _ in Mix.Error -> IO.puts("refused " <> t) end end|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: @package,
      env: [{"GATEHOUSE_ACTOR", "person"}, {"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}],
      stderr_to_stdout: true
    )
  end

  @tag subject: "verification/FR-1106/S2"
  test "an approve, a status and an ids refusal each append one row with its key",
       %{tmp_dir: root} do
    config(root, [])

    change(root, "started", %{
      "proposal.md" => "## Why\n\nSecret zebra reasons.\n",
      "specs/verification/spec.md" => added("verification/FR-1008")
    })

    put(root, "openspec/changes/started/.openspec.yaml", "status: in-progress\n")
    change(root, "renamed", %{"specs/verification/spec.md" => added("verification/FR-1008")})
    put(root, "openspec/changes/renamed/.openspec.yaml", "status: complete\n")
    git_init(root)
    commit(root, "fixture")
    git(root, ~w(checkout -q -b lane))

    {out, 0} =
      run_tasks(root, [
        {"gatehouse.openspec.approve", ["started"]},
        {"gatehouse.openspec.status", []},
        {"gatehouse.openspec.ids", []}
      ])

    assert out =~ "refused gatehouse.openspec.approve"
    assert out =~ "refused gatehouse.openspec.status"
    assert out =~ "refused gatehouse.openspec.ids"

    {head, 0} = System.cmd("git", ~w(rev-parse --short HEAD), cd: root)
    head = String.trim(head)

    rows = ledger_rows(root)
    assert length(rows) == 3
    assert Enum.all?(rows, &match?([_time, _source, _key, "lane", ^head, _fix], &1))

    assert Enum.map(rows, &Enum.slice(&1, 1, 2)) == [
             ["approve", "Gatehouse.OpenSpec.Approve.refusal:not-draft"],
             ["status", "Gatehouse.OpenSpec.Status.rows:off_vocabulary"],
             ["ids", "Gatehouse.OpenSpec.Ids.collisions:two_changes"]
           ]

    text = File.read!(Path.join(root, ".git/gatehouse/friction.tsv"))
    refute text =~ "zebra"
    refute text =~ "in-progress"
    refute text =~ "complete"
    refute text =~ "FR-1008"
  end

  test "a commit the plugin's precommit hook blocks appends one row", %{tmp_dir: root} do
    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/usr/bin/env bash\necho 'step failed'\nexit 1\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)

    project = Path.join(root, "project")
    File.mkdir_p!(project)
    File.write!(Path.join(project, ".gatehouse.exs"), "[]\n")
    git_init(project)
    commit(project, "base")

    input = Path.join(root, "input.json")
    command = "git commit -m 'WIP zebra'"
    File.write!(input, JSON.encode!(%{tool_input: %{command: command}, cwd: project}))
    script = Path.join(@package, "priv/claude_plugin/scripts/precommit.sh")

    assert {out, 2} =
             System.cmd("bash", ["-c", ~s(exec "$0" < "$1" 2>&1), script, input],
               env: [{"PATH", bin <> ":" <> System.get_env("PATH")}]
             )

    assert out == "step failed\n"

    assert [[_time, "plugin:precommit", "plugin:precommit:mix-precommit", "main", _head, _fix]] =
             ledger_rows(project)

    refute File.read!(Path.join(project, ".git/gatehouse/friction.tsv")) =~ "zebra"
  end
end
