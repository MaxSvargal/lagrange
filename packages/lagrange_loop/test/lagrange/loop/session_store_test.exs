# protects: coding-loop/FR-1911 a loop turn keeps its cwd's project directory in the host's session store, linked from the turn's account and open to the loop group, so another account's uid can resume it
defmodule Lagrange.Loop.SessionStoreTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Loop.Agent.Cli

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp request(cwd, store),
    do:
      %{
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
      |> then(&if(store, do: Map.put(&1, :sessions, store), else: &1))

  # A turn whose CLI writes its transcript 0600 under `projects/<slug>` of
  # `home`, the way the agent CLI does; returns that path.
  defp turn!(dir, home, store) do
    work = Path.join(dir, "work") |> tap(&File.mkdir_p!/1)
    project = Path.join([home, ".claude", "projects", Cli.slug(work)])
    cli = Path.join(dir, "claude")

    File.write!(cli, """
    #!/bin/sh
    mkdir -p "#{project}"
    echo t > "#{project}/s1.jsonl" && chmod 600 "#{project}/s1.jsonl"
    echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
    """)

    File.chmod!(cli, 0o755)

    assert {:ok, %{session_id: "s1"}} =
             Cli.turn(request(work, store), executable: cli, home: home)

    project
  end

  defp mode(path), do: File.stat!(path).mode

  defp open?(path), do: Bitwise.band(mode(path), 0o060) == 0o060

  describe "coding-loop/FR-1911/S1" do
    @describetag scenario: "coding-loop/FR-1911/S1"

    test "a loop turn's project directory links into the store, open to the group",
         %{tmp_dir: dir} do
      store = Path.join(dir, "sessions")
      project = turn!(dir, Path.join(dir, "home"), store)
      kept = Path.join(store, Path.basename(project))

      assert {:ok, ^kept} = File.read_link(project)
      assert open?(Path.join(kept, "s1.jsonl"))
      assert Bitwise.band(mode(kept), 0o2070) == 0o2070
    end

    test "a turn with no store leaves the account's projects as the CLI wrote them",
         %{tmp_dir: dir} do
      project = turn!(dir, Path.join(dir, "home"), nil)

      assert {:error, :einval} = File.read_link(project)
      assert Bitwise.band(mode(Path.join(project, "s1.jsonl")), 0o077) == 0
    end

    test "a real project directory of the account is moved into the store once",
         %{tmp_dir: dir} do
      home = Path.join(dir, "home")
      store = Path.join(dir, "sessions")
      old = Path.join([home, ".claude", "projects", Cli.slug(Path.join(dir, "work"))])
      File.mkdir_p!(old)
      File.write!(Path.join(old, "old.jsonl"), "o")
      File.chmod!(Path.join(old, "old.jsonl"), 0o600)

      assert turn!(dir, home, store) == old
      kept = Path.join(store, Path.basename(old))
      assert {:ok, ^kept} = File.read_link(old)
      assert File.read!(Path.join(kept, "old.jsonl")) == "o"
      assert open?(Path.join(kept, "old.jsonl"))
    end

    # The recorded shape: the run's session ran in slot 3; its answer is
    # delivered in slot 7, whose project directory does not hold it.
    test "a resumed session the store keeps under another cwd is copied into this cwd's",
         %{tmp_dir: dir} do
      home = Path.join(dir, "home")
      store = Path.join(dir, "sessions")
      work = Path.join(dir, "work") |> tap(&File.mkdir_p!/1)
      other = Path.join(store, Cli.slug(Path.join(dir, "slot-3")))
      File.mkdir_p!(other)
      File.write!(Path.join(other, "s1.jsonl"), "earlier turns\n")
      cli = Path.join(dir, "claude")
      here = Path.join([home, ".claude", "projects", Cli.slug(work), "s1.jsonl"])

      File.write!(cli, """
      #!/bin/sh
      [ -f "#{here}" ] || { echo "No conversation found with session ID: s1" >&2; exit 1; }
      echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
      """)

      File.chmod!(cli, 0o755)
      request = %{request(work, store) | resume: "s1"}

      assert {:ok, %{session_id: "s1"}} = Cli.turn(request, executable: cli, home: home)
      assert File.read!(Path.join([store, Cli.slug(work), "s1.jsonl"])) == "earlier turns\n"
      assert File.read!(Path.join(other, "s1.jsonl")) == "earlier turns\n"
    end

    test "a real project directory whose entries the store already holds is left and logged",
         %{tmp_dir: dir} do
      home = Path.join(dir, "home")
      store = Path.join(dir, "sessions")
      slug = Cli.slug(Path.join(dir, "work"))
      old = Path.join([home, ".claude", "projects", slug])
      File.mkdir_p!(Path.join(old, "memory"))
      File.mkdir_p!(Path.join([store, slug, "memory"]))

      log = capture_log(fn -> assert turn!(dir, home, store) == old end)

      assert log =~ "left: #{old}"
      assert {:error, :einval} = File.read_link(old)
      assert File.dir?(Path.join(old, "memory"))
    end
  end
end
