# protects: coding-loop/FR-1911 a turn opens its session's files in the host's session store to the loop group, so another account's uid can resume it
defmodule Lagrange.Loop.SessionStoreTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Agent.Cli

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp request(cwd),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: cwd,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [{"CLAUDE_CONFIG_DIR", false}],
      on_call: fn _, _ -> :cont end
    }

  # A home whose `.claude/projects` is `projects` (a link to `store` when
  # `store` is given), and a CLI that writes a 0600 transcript the way the
  # agent CLI does.
  defp turn!(dir, work, store) do
    home = Path.join(dir, "home")
    claude = Path.join(home, ".claude") |> tap(&File.mkdir_p!/1)
    projects = Path.join(claude, "projects")

    if store,
      do: File.ln_s!(store |> tap(&File.mkdir_p!/1), projects),
      else: File.mkdir_p!(projects)

    project = Path.join(projects, String.replace(work, ~r/[^a-zA-Z0-9]/, "-"))
    cli = Path.join(dir, "claude")

    File.write!(cli, """
    #!/bin/sh
    mkdir -p "#{project}"
    (umask 077 && echo t > "#{project}/s1.jsonl")
    echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
    """)

    File.chmod!(cli, 0o755)
    assert {:ok, %{session_id: "s1"}} = Cli.turn(request(work), executable: cli, home: home)
    project
  end

  defp mode(path), do: File.stat!(path).mode

  describe "coding-loop/FR-1911/S1" do
    @describetag scenario: "coding-loop/FR-1911/S1"

    test "a turn leaves its transcript and project directory open to the group in the store",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work") |> tap(&File.mkdir_p!/1)
      project = turn!(dir, work, Path.join(dir, "store"))

      assert Bitwise.band(mode(Path.join(project, "s1.jsonl")), 0o060) == 0o060
      assert Bitwise.band(mode(project), 0o2070) == 0o2070
    end

    test "a projects directory that is not the store link is left as the CLI wrote it",
         %{tmp_dir: dir} do
      work = Path.join(dir, "work") |> tap(&File.mkdir_p!/1)
      project = turn!(dir, work, nil)

      assert Bitwise.band(mode(Path.join(project, "s1.jsonl")), 0o077) == 0
    end
  end
end
