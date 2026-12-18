# protects: deployment/FR-604 a mirror's pre-receive hook refuses a push whose new commits hold Cyrillic in a message unless the pushed tip chooses `cyrillic: :allow`, for every product mirror, and lets existing history and English pushes through; deployment/FR-9179 a forward target's mirror does not judge a push its listed forwarder sends
defmodule LagrangeHost.LoopHostMsgcheckHookTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @hook Path.join(@role, "files/lagrange-msgcheck-pre-receive")

  # Built from code points so this file holds no Cyrillic.
  @russian <<0x041F::utf8, 0x0440::utf8, 0x0438::utf8, 0x0432::utf8, 0x0435::utf8, 0x0442::utf8>>

  defp git(dir, args, opts \\ []) do
    System.cmd("git", args, [cd: dir, stderr_to_stdout: true] ++ opts)
  end

  defp git!(dir, args) do
    {out, 0} = git(dir, args)
    String.trim(out)
  end

  defp commit!(dir, file, message) do
    File.write!(Path.join(dir, file), file)
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", message])
    git!(dir, ["rev-parse", "HEAD"])
  end

  # A bare mirror with the hook, a clone holding Cyrillic history already pushed to it.
  setup %{tmp_dir: dir} do
    mirror = Path.join(dir, "mirror.git")
    work = Path.join(dir, "work")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    File.cp!(@hook, Path.join(mirror, "hooks/pre-receive"))
    File.chmod!(Path.join(mirror, "hooks/pre-receive"), 0o755)

    git!(dir, ["init", "-q", "-b", "main", work])
    git!(work, ["config", "user.email", "t@example.invalid"])
    git!(work, ["config", "user.name", "T"])
    git!(work, ["remote", "add", "origin", mirror])
    # History made before the hook existed: not judged. Seed it past the hook.
    commit!(work, "a.txt", "Old " <> @russian)
    File.rm!(Path.join(mirror, "hooks/pre-receive"))
    git!(work, ["push", "-q", "origin", "main"])
    File.cp!(@hook, Path.join(mirror, "hooks/pre-receive"))
    File.chmod!(Path.join(mirror, "hooks/pre-receive"), 0o755)
    {:ok, mirror: mirror, work: work}
  end

  @tag scenario: "deployment/FR-604/S1"
  test "an English push on top of Cyrillic history passes", %{work: work} do
    commit!(work, "b.txt", "Add b\n\nChange: x")
    assert {_, 0} = git(work, ["push", "-q", "origin", "main"])
  end

  @tag scenario: "deployment/FR-604/S2"
  test "a Russian quote in a person trailer is refused, naming the sha and the line", ctx do
    sha = commit!(ctx.work, "b.txt", "Approve x\n\nPerson: " <> @russian)

    assert {out, status} = git(ctx.work, ["push", "origin", "main"])
    assert status != 0
    assert out =~ "commit #{sha} holds Cyrillic on message line 3"
    refute out =~ @russian
    assert git!(ctx.mirror, ["rev-parse", "main"]) != sha
  end

  @tag scenario: "deployment/FR-604/S3"
  test "a merge commit and a fixup in the pushed range are judged, a clean sibling is not", ctx do
    git!(ctx.work, ["switch", "-q", "-c", "side"])
    commit!(ctx.work, "s.txt", "Side work")
    git!(ctx.work, ["switch", "-q", "main"])
    commit!(ctx.work, "m.txt", "Main work")
    git!(ctx.work, ["merge", "-q", "--no-ff", "-m", "Merge side " <> @russian, "side"])
    merge = git!(ctx.work, ["rev-parse", "HEAD"])
    fix = commit!(ctx.work, "f.txt", "fixup! Main work " <> @russian)

    assert {out, status} = git(ctx.work, ["push", "origin", "main", "side"])
    assert status != 0
    assert out =~ merge
    assert out =~ fix
    assert {_, absent} = git(ctx.mirror, ["rev-parse", "-q", "--verify", "refs/heads/side"])
    assert absent != 0
  end

  @tag scenario: "deployment/FR-604/S4"
  test "a new branch with no new commit and a deletion pass", ctx do
    assert {_, 0} = git(ctx.work, ["push", "-q", "origin", "main:refs/heads/copy"])
    assert {_, 0} = git(ctx.work, ["push", "-q", "origin", ":refs/heads/copy"])
  end

  # A tip's own choice: the pushed `.gatehouse.exs` text list (deployment/FR-604/S7 to S11).
  defp config!(work, text) do
    File.write!(
      Path.join(work, ".gatehouse.exs"),
      "[\n  gates: [preset: :product],\n#{text}\n]\n"
    )

    git!(work, ["add", "-A"])
  end

  defp commit_config!(work, text, message) do
    config!(work, text)
    git!(work, ["-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", message])
    git!(work, ["rev-parse", "HEAD"])
  end

  @tag scenario: "deployment/FR-604/S7"
  test "a tip that chooses cyrillic allow passes Cyrillic messages, the choice's own commit too",
       ctx do
    commit_config!(ctx.work, "  text: [cyrillic: :allow]", "Allow " <> @russian)
    commit!(ctx.work, "b.txt", "Second " <> @russian)

    assert {_, 0} = git(ctx.work, ["push", "-q", "origin", "main"])
  end

  @tag scenario: "verification/FR-9190/S2"
  test "a tip that scopes the check to code passes Cyrillic messages", ctx do
    commit_config!(ctx.work, "  text: [cyrillic: [code: :warn]]", "Warn " <> @russian)
    commit!(ctx.work, "b.txt", "Second " <> @russian)

    assert {_, 0} = git(ctx.work, ["push", "-q", "origin", "main"])
  end

  @tag scenario: "deployment/FR-604/S8"
  test "no setting, forbid, a comment, another key, a longer name or two lists keep the check",
       ctx do
    refused = [
      "  gates: []",
      "  text: [cyrillic: :forbid]",
      "  text: [cyrillic: :forbid, cyrillic: :allow]",
      "  # text: [cyrillic: :allow]\n  text: []",
      "  other: [cyrillic: :allow]",
      "  text: [cyrillic: :allowed]",
      "  text: [cyrillic: :allow],\n  text: [cyrillic: :forbid]"
    ]

    for {text, i} <- Enum.with_index(refused) do
      commit_config!(ctx.work, text, "Config #{i}")
      sha = commit!(ctx.work, "c#{i}.txt", "Reply " <> @russian)

      assert {out, status} = git(ctx.work, ["push", "origin", "main"])
      assert status != 0, "pushed with #{inspect(text)}"
      assert out =~ "commit #{sha} holds Cyrillic"
      git!(ctx.work, ["reset", "-q", "--hard", "origin/main"])
    end
  end

  @tag scenario: "deployment/FR-604/S9"
  test "the tip decides: a push that turns the choice off is judged whole", ctx do
    first = commit_config!(ctx.work, "  text: [cyrillic: :allow]", "Allow " <> @russian)
    commit_config!(ctx.work, "  text: [cyrillic: :forbid]", "Forbid again")

    assert {out, status} = git(ctx.work, ["push", "origin", "main"])
    assert status != 0
    assert out =~ "commit #{first} holds Cyrillic"
  end

  @tag scenario: "deployment/FR-604/S10"
  test "the choice is read per ref: an allowing branch passes, a plain one in the same push is refused",
       ctx do
    git!(ctx.work, ["switch", "-q", "-c", "open"])
    commit_config!(ctx.work, "  text: [cyrillic: :allow]", "Open " <> @russian)
    git!(ctx.work, ["switch", "-q", "main"])
    bad = commit!(ctx.work, "m.txt", "Closed " <> @russian)

    assert {out, status} = git(ctx.work, ["push", "origin", "main", "open"])
    assert status != 0
    assert out =~ "commit #{bad} holds Cyrillic"
    assert out =~ "(refs/heads/main)"
    refute out =~ "(refs/heads/open)"
  end

  @tag scenario: "deployment/FR-604/S11"
  test "a new branch and a deletion behave as before on an allowing tip", ctx do
    commit_config!(ctx.work, "  text: [cyrillic: :allow]", "Allow")
    assert {_, 0} = git(ctx.work, ["push", "-q", "origin", "main"])
    assert {_, 0} = git(ctx.work, ["push", "-q", "origin", "main:refs/heads/copy"])
    assert {_, 0} = git(ctx.work, ["push", "-q", "origin", ":refs/heads/copy"])
  end

  @tag scenario: "deployment/FR-9179/S1"
  test "a target's listed forwarder is not judged again, a direct push is", ctx do
    git!(ctx.mirror, ["config", "receive.advertisePushOptions", "true"])
    target = "primary=dev1@10.0.0.1:/srv/git/resher.git\nfrom=dev\n"

    rows = [
      {"the listed forwarder", target, ["lagrange-forward=dev"], :admitted},
      {"no option on an unarmed target", target, [], :judged},
      {"a host the target does not list", target, ["lagrange-forward=intruder"], :judged},
      {"the forwarder's option on a mirror that is no target", nil, ["lagrange-forward=dev"],
       :judged}
    ]

    for {{label, file, options, result}, i} <- Enum.with_index(rows) do
      path = Path.join(ctx.mirror, "lagrange-forward-target")
      if file, do: File.write!(path, file), else: File.rm_rf!(path)
      File.rm_rf!(Path.join(ctx.mirror, "lagrange-forward-armed"))
      sha = commit!(ctx.work, "fw#{i}.txt", "Reply " <> @russian)

      {out, status} =
        git(ctx.work, ["push"] ++ Enum.map(options, &"--push-option=#{&1}") ++ ["origin", "main"])

      case result do
        :admitted ->
          assert status == 0 and git!(ctx.mirror, ["rev-parse", "main"]) == sha,
                 "#{label}: #{out}"

        :judged ->
          assert status != 0 and out =~ "commit #{sha} holds Cyrillic", "#{label}: #{out}"
          git!(ctx.work, ["reset", "-q", "--hard", "origin/main"])
      end
    end
  end

  @tag scenario: "deployment/FR-604/S5"
  test "the role installs the hook on every repository row whatever its settings" do
    mirrors = File.read!(Path.join(@role, "tasks/mirrors.yml"))
    [_, task] = String.split(mirrors, "lagrange-msgcheck-pre-receive", parts: 2)
    task = task |> String.split("\n- name:", parts: 2) |> hd()

    assert task =~ ~s|hooks/pre-receive|
    assert task =~ ~s|loop: "{{ lagrange_loop_repos }}"|
    refute task =~ "when:"
  end

  @tag scenario: "deployment/FR-604/S6"
  test "the hook's pattern is the one Gatehouse.Text generates" do
    [_, block] =
      Regex.run(
        ~r/# BEGIN generated by Gatehouse.Text\n(.*)\n# END generated/s,
        File.read!(@hook)
      )

    assert block <> "\n" == Gatehouse.Text.cyrillic_byte_pattern()
  end
end
