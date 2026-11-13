defmodule Gatehouse.OpenSpec.ProtectedPathsHookTest do
  @moduledoc """
  The plugin's protected-path guard for Bash parses a command without
  failing and denies exactly the writes under a `readonly:` path
  (`verification/FR-1209`). Each case feeds the hook's JSON to the guard
  with a fixture `.gatehouse.exs`.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1209 - no false refusal for a bracket in a
  # pattern or a variable path, and every real write to a read-only path is
  # still refused.

  alias Gatehouse.OpenSpec.ProtectedPaths

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "openspec/specs/testing"))
    File.mkdir_p!(Path.join(dir, "lib"))

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      ~s([readonly: ["openspec/specs/**", "docs/adr/**"]]\n)
    )

    {:ok, root: dir}
  end

  defp run(command, cwd) do
    ProtectedPaths.hook(
      JSON.encode!(%{tool_name: "Bash", cwd: cwd, tool_input: %{command: command}})
    )
  end

  defp denied!(command, cwd) do
    assert {2, message} = run(command, cwd), "not denied: #{command}"
    message
  end

  defp allowed!(command, cwd), do: assert({0, ""} = run(command, cwd), "denied: #{command}")

  @tag subject: "verification/FR-1209/S1"
  test "a bracket in a grep pattern is allowed", %{root: root} do
    allowed!(~S|grep -n "a\[0\]" lib/x.ex > /tmp/out.txt|, root)
    allowed!(~S(grep -n 'a\[0' lib/x.ex 2>&1 | head), root)
    allowed!(~S|grep -rn "foo\[" openspec/specs/ > /tmp/out.txt|, root)
  end

  @tag subject: "verification/FR-1209/S2"
  test "a target in a variable outside the read-only paths is allowed", %{root: root} do
    allowed!("S=/tmp/scratch; cmd > $S/out.json", root)
    allowed!(~S|S=/tmp/scratch; cmd > "${S}/out.json"|, root)
    allowed!("cat x > $(mktemp)", root)
    allowed!("cmd > /tmp/*.log", root)
  end

  @tag subject: "verification/FR-1209/S3"
  test "a write to a read-only path is denied and named", %{root: root} do
    assert denied!("echo x >> openspec/specs/testing/spec.md", root) =~
             "openspec/specs/testing/spec.md"

    assert denied!("sed -i '' s/a/b/ openspec/specs/testing/spec.md", root) =~
             "openspec/specs/testing/spec.md"
  end

  @tag subject: "verification/FR-1209/S4"
  test "an unbalanced quote is judged by its literal text", %{root: root} do
    denied!(~S|echo "oops > openspec/specs/x.md|, root)
    allowed!(~S|echo "oops > lib/x.md|, root)
    allowed!(~S|echo 'a\[|, root)
  end

  describe "the old true denials still hold" do
    test "redirections of every form", %{root: root} do
      for command <- [
            "echo x > openspec/specs/a.md",
            "echo x >| openspec/specs/a.md",
            "echo x 2> openspec/specs/a.md",
            "echo x &> openspec/specs/a.md",
            "echo x &>> openspec/specs/a.md",
            "echo x >&openspec/specs/a.md",
            "cat > openspec/specs/a.md <<EOF\nbody\nEOF",
            "echo a && echo x > docs/adr/0001.md",
            "false || echo x > docs/adr/0001.md",
            "echo a; echo x > docs/adr/0001.md",
            "echo a\necho x > docs/adr/0001.md"
          ] do
        denied!(command, root)
      end
    end

    test "writing commands", %{root: root} do
      for command <- [
            "echo x | tee openspec/specs/a.md",
            "echo x | tee -a /tmp/ok openspec/specs/a.md",
            "cp /tmp/a openspec/specs/a.md",
            "cp -r /tmp/a docs/adr/",
            "cp -t openspec/specs/ /tmp/a",
            "mv /tmp/a openspec/specs/a.md",
            "mv openspec/specs/a.md /tmp/a",
            "rm openspec/specs/testing/spec.md",
            "rm -rf openspec/specs",
            "rm -rf docs/adr",
            "install -m 644 /tmp/a openspec/specs/a.md",
            "ln -s /tmp/a openspec/specs/a.md",
            "touch openspec/specs/new.md",
            "truncate -s 0 openspec/specs/a.md",
            "mkdir openspec/specs/new",
            "dd if=/tmp/a of=openspec/specs/a.md",
            "sed -i.bak s/a/b/ openspec/specs/a.md",
            "sed -i -e s/a/b/ openspec/specs/a.md",
            "sed --in-place s/a/b/ openspec/specs/a.md",
            "sudo tee openspec/specs/a.md",
            "FOO=1 tee openspec/specs/a.md",
            "/usr/bin/tee openspec/specs/a.md",
            "git rm openspec/specs/a.md",
            "git mv /tmp/a openspec/specs/a.md"
          ] do
        denied!(command, root)
      end
    end

    test "other spellings of the same path", %{root: root} do
      for command <- [
            "echo x > ./openspec/specs/a.md",
            "echo x > openspec/../openspec/specs/a.md",
            "echo x > #{root}/openspec/specs/a.md",
            ~s|echo x > "openspec/specs/a b.md"|,
            "echo x > 'openspec/specs/a.md'",
            "echo x > openspec/specs/\\a.md",
            "echo x > openspec/specs/$NAME.md",
            "echo x > $ROOT/openspec/specs/a.md",
            "echo x > openspec/specs/*.md",
            "echo x > `pwd`/openspec/specs/a.md"
          ] do
        denied!(command, root)
      end
    end

    test "a changed working directory", %{root: root} do
      denied!("cd openspec && echo x > specs/a.md", root)
      denied!("cd openspec/specs && touch a.md", root)
      denied!("(cd openspec/specs && touch a.md)", root)
      denied!("cd #{root}/openspec/specs; touch a.md", root)
      denied!("touch a.md", Path.join(root, "openspec/specs"))
      denied!("cd lib && cd ../openspec/specs && touch a.md", root)
      denied!("git -C openspec/specs rm a.md", root)
      denied!("git -C #{root} mv /tmp/a docs/adr/a.md", Path.join(root, "lib"))
      denied!("cd $SOMEWHERE && echo x > openspec/specs/a.md", root)
      allowed!("(cd openspec/specs && true); touch lib/a.ex", root)
      allowed!("cd lib && touch a.ex", root)
    end

    test "code a shell runs inline", %{root: root} do
      denied!(~s|bash -c 'echo x > openspec/specs/a.md'|, root)
      denied!(~s|sh -c "cd openspec && touch specs/a.md"|, root)
      denied!("eval 'touch openspec/specs/a.md'", root)
      allowed!(~s|bash -c 'echo x > /tmp/a.md'|, root)
    end
  end

  describe "correct commands are allowed" do
    test "reading a read-only path", %{root: root} do
      for command <- [
            "cat openspec/specs/testing/spec.md",
            "grep -n foo openspec/specs/testing/spec.md > /tmp/o",
            "cp openspec/specs/testing/spec.md /tmp/copy.md",
            "sed -n 1,5p openspec/specs/testing/spec.md",
            "sed s/a/b/ openspec/specs/testing/spec.md > /tmp/o",
            "ls openspec/specs | head",
            "git log -- openspec/specs",
            "git -C #{root} diff openspec/specs",
            "cd openspec/specs && ls",
            "diff -u openspec/specs/a docs/adr/b > /tmp/o",
            "cat openspec/specs/a 2>&1 >/dev/null",
            "echo done >&2",
            "cmd 2>&1",
            "wc -l < openspec/specs/testing/spec.md"
          ] do
        allowed!(command, root)
      end
    end

    test "text that only mentions a read-only path", %{root: root} do
      allowed!(~S|echo "openspec/specs/x" > /tmp/o|, root)
      allowed!(~S|echo 'edit openspec/specs/x' > lib/note.txt|, root)
      allowed!("cat > /tmp/o <<EOF\nopenspec/specs/x\nEOF", root)
      allowed!("cat <<'EOF' > lib/x.ex\nopenspec/specs/x > docs/adr/y\nEOF", root)
      allowed!("echo hi # > openspec/specs/x", root)
      allowed!(~S|git commit -m "touch openspec/specs/x"|, root)
    end

    test "writes outside the read-only paths", %{root: root} do
      for command <- [
            "echo x > lib/a.ex",
            "echo x > openspec/changes/c/proposal.md",
            "echo x > openspec/specs-draft/a.md",
            "echo x > /tmp/openspec/specs/a.md",
            "rm -rf _build",
            "rm lib/a.ex openspec/changes/x.md",
            "cp /tmp/a lib/a.ex",
            "tee /tmp/a < openspec/specs/a",
            "sed -i s/a/b/ lib/a.ex",
            "mkdir -p tmp/new",
            "touch ~/note"
          ] do
        allowed!(command, root)
      end
    end
  end

  describe "the plugin registration" do
    test "hooks.json runs the guard before Bash commands and the script lets bad input through" do
      package = Path.expand("../../..", __DIR__)
      hooks = JSON.decode!(File.read!(Path.join(package, "priv/claude_plugin/hooks/hooks.json")))

      commands =
        for entry <- hooks["hooks"]["PreToolUse"],
            entry["matcher"] == "Bash",
            h <- entry["hooks"],
            do: h["command"]

      assert Enum.any?(commands, &String.ends_with?(&1, "scripts/protected-paths.sh"))

      script = Path.join(package, "priv/claude_plugin/scripts/protected-paths.sh")

      assert {_, 0} =
               System.cmd("bash", ["-c", ~s(bash "$0" < /dev/null), script],
                 stderr_to_stdout: true
               )
    end
  end

  describe "the guard never fails" do
    test "odd input is allowed or judged, never an error", %{root: root} do
      assert {0, ""} = ProtectedPaths.hook("")
      assert {0, ""} = ProtectedPaths.hook("not json")
      assert {0, ""} = ProtectedPaths.hook(~S|{"tool_input": {"command": 5}}|)
      assert {0, ""} = ProtectedPaths.hook(~S|{"tool_input": {}}|)

      assert {0, ""} =
               ProtectedPaths.hook(
                 JSON.encode!(%{cwd: "/nonexistent/x", tool_input: %{command: "echo"}})
               )

      for command <- [
            "",
            ">",
            ">>",
            "<<",
            "<<EOF",
            "cat <<",
            "echo $(",
            "echo ${",
            "echo `",
            "echo \\",
            "(((",
            ")))",
            "[[ [ ]] \\[ \\] *[ ?[ {",
            String.duplicate("a\\[", 5000)
          ] do
        assert {code, _} = run(command, root)
        assert code in [0, 2]
      end

      globs = ["openspec/specs/**"]

      assert :allow =
               ProtectedPaths.judge("echo " <> <<255, 254, 0>> <> " > x", root, root, globs)

      assert {:deny, _, _} =
               ProtectedPaths.judge(<<255>> <> " > openspec/specs/x", root, root, globs)
    end

    test "with no read-only setting or no repository everything is allowed", %{tmp_dir: dir} do
      bare = Path.join(dir, "bare")
      File.mkdir_p!(bare)
      File.write!(Path.join(bare, ".gatehouse.exs"), "[]\n")
      allowed!("echo x > openspec/specs/a.md", bare)
    end
  end
end
