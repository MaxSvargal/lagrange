# protects: verification/FR-1100 - the commit-msg hook repairs a message's
# layout in place and still refuses what needs judgment; verification/FR-1102
# - each refusal of the commit-msg and pre-commit hooks ends with its fix line.
defmodule Gatehouse.CommitMsgRepairTest do
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @priv Path.expand("../../priv", __DIR__)
  @hook Path.join(@priv, "githooks/commit-msg")
  @pre_commit Path.join(@priv, "githooks/pre-commit")
  @scripts ~w(commit-msg-repair commit-msg-text fix-line format-inputs.exs pre-commit)
  @author ["-c", "user.name=t", "-c", "user.email=t@t"]

  # The scenarios over a hook wait while the hook lacks the repair.
  @external_resource @hook
  @external_resource @pre_commit
  @commit_msg_wired File.read!(@hook) =~ "commit-msg-repair"

  # A repository whose hooks are Lagrange's own, as `mix setup` installs
  # them, with gatehouse's scripts at the path the hooks call.
  defp fixture(root) do
    File.mkdir_p!(root)
    git!(root, ["init", "-q", "-b", "main"])

    for {hook, source} <- [{"commit-msg", @hook}, {"pre-commit", @pre_commit}],
        File.exists?(source) do
      put!(root, "packages/gatehouse/priv/githooks/#{hook}", File.read!(source))
      File.chmod!(Path.join(root, "packages/gatehouse/priv/githooks/#{hook}"), 0o755)
    end

    for script <- @scripts do
      rel = "packages/gatehouse/priv/githooks/#{script}"
      put!(root, rel, File.read!(Path.join([@priv, "githooks", script])))
      File.chmod!(Path.join(root, rel), 0o755)
    end

    put!(
      root,
      "packages/gatehouse/priv/refusal_fixes.tsv",
      File.read!(Path.join(@priv, "refusal_fixes.tsv"))
    )

    put!(root, ".gatehouse.exs", inspect(text: [cyrillic: :forbid]))
    # The pre-commit hook formats only the formatter's inputs (FR-1290).
    put!(root, ".formatter.exs", ~s([inputs: ["lib/**/*.ex"]]\n))

    git!(root, ["config", "core.hooksPath", "packages/gatehouse/priv/githooks"])
    git!(root, ["add", "-A"])
    git!(root, @author ++ ["commit", "-q", "--no-verify", "-m", "Base"])
    root
  end

  defp commit(root, message, flags \\ [], env \\ []) do
    put!(root, "file.txt", message)
    git!(root, ["add", "file.txt"])
    msg = Path.join(root, "MSG")
    File.write!(msg, message)

    System.cmd("git", @author ++ ["commit", "-q"] ++ flags ++ ["-F", msg],
      cd: root,
      env: [{"GATEHOUSE_ACTOR", nil} | env],
      stderr_to_stdout: true
    )
  end

  defp head_message(root), do: git!(root, ["log", "-1", "--format=%B"])

  defp words(text), do: String.split(text)

  defp last_line(out), do: out |> String.trim_trailing() |> String.split("\n") |> List.last()

  defp col(n, word \\ "word") do
    Stream.cycle([word])
    |> Enum.reduce_while("", fn w, acc ->
      next = if acc == "", do: w, else: acc <> " " <> w
      if String.length(next) > n, do: {:halt, acc}, else: {:cont, next}
    end)
    |> String.pad_trailing(n, "x")
  end

  describe "commit-msg" do
    unless @commit_msg_wired do
      @describetag skip: "the commit-msg hook does not call commit-msg-repair yet"
    end

    @tag subject: "verification/FR-1100/S1"
    test "a lowercase subject with a period and a wide paragraph are repaired", %{
      tmp_dir: root
    } do
      fixture(root)
      paragraph = col(80) <> "\n" <> "and a second line that continues the paragraph"
      typed = "fix the parser.\n\n" <> paragraph <> "\n"

      assert {out, 0} = commit(root, typed)

      message = head_message(root)
      [subject | _] = String.split(message, "\n")
      assert subject == "Fix the parser"
      assert Enum.all?(String.split(message, "\n"), &(String.length(&1) <= 72))
      assert words(message) == words("Fix the parser\n\n" <> paragraph)
      assert out =~ "repaired: subject capitalised"
      assert out =~ "repaired: final period dropped from the subject"
      assert out =~ "repaired: body rewrapped at 72"
    end

    # A collating locale sorts "F" between "a" and "z", so an `[a-z]` of the
    # shell takes it (bash as `sh`); the C locale does not.
    @tag subject: "gates/FR-1994/a-capital-subject-is-not-lowercase"
    test "a subject with a capital is neither repaired nor called lowercase in any locale", %{
      tmp_dir: root
    } do
      fixture(root)

      for locale <- ["C", "en_US.UTF-8"], subject <- ["Fix the parser", "Bound the queue"] do
        assert {out, 0} = commit(root, "#{subject}\n\n#{locale}\n", [], [{"LC_ALL", locale}])
        refute out =~ "commit-msg", "#{subject} under #{locale}:\n#{out}"
      end

      assert {out, 0} = commit(root, "fix it\n", [], [{"LC_ALL", "en_US.UTF-8"}])
      assert out =~ "repaired: subject capitalised"
    end

    @tag subject: "verification/FR-1100/S2"
    test "trailers, indented lines and a URL line are kept as typed", %{tmp_dir: root} do
      fixture(root)
      trailer = "Reviewed-by: " <> col(67, "Name")
      indented = "    " <> col(76, "code")
      url = "see https://example.com/" <> String.duplicate("a", 70) <> " for it"
      typed = "Keep the layout\n\nA short paragraph.\n\n#{indented}\n\n#{url}\n\n#{trailer}\n"

      assert String.length(trailer) == 80
      assert String.length(indented) == 80
      assert {out, 0} = commit(root, typed)

      lines = String.split(head_message(root), "\n")
      assert trailer in lines
      assert indented in lines
      assert url in lines
      refute out =~ "repaired"
    end

    @tag subject: "verification/FR-1100/S3"
    test "a one-token long subject and a past-tense subject are committed unchanged with a warning",
         %{tmp_dir: root} do
      fixture(root)

      for {typed, finding} <- [
            {"S" <> String.duplicate("x", 79) <> "\n", "subject is 80 characters"},
            {"Added a thing\n", "subject opens with \"Added\""}
          ] do
        assert {out, 0} = commit(root, typed)
        assert out =~ "commit-msg  warning: " <> finding
        assert File.read!(Path.join(root, ".git/COMMIT_EDITMSG")) == typed
        assert last_line(out) =~ ~r/^fix: \S/
      end
    end

    @tag subject: "verification/FR-1208/S1"
    test "an overlong subject of words is folded and the commit succeeds", %{tmp_dir: root} do
      fixture(root)
      typed = col(85, "Shorten") <> "\n\nBody line.\n"

      assert {_out, 0} = commit(root, typed)
      [subject, "", folded, "", "Body line." | _] = String.split(head_message(root), "\n")
      assert String.length(subject) <= 72 and String.ends_with?(subject, " ...")
      assert String.starts_with?(folded, "...")
    end

    # The repair capitalises every subject the lowercase check would name
    # and rewraps every body line the width check would name, so those two
    # refusals are not reachable through a commit.
    @repaired_first ~w(commit_msg.subject_lowercase commit_msg.body_wide)

    # gates/FR-1994: a style finding is a warning with its fix line.
    @warned [
      {"S" <> String.duplicate("x", 79) <> "\n", "commit_msg.subject_long"},
      {"Fix the parser..\n", "commit_msg.subject_period"},
      {"Added a thing\n", "commit_msg.subject_past_tense"},
      {"WIP on the parser\n", "commit_msg.subject_placeholder"},
      {"Fix the parser\nsecond line\n", "commit_msg.line_two"}
    ]

    @tag subject: ["verification/FR-1102/S2", "gates/FR-1994/S1", "gates/FR-1994/S2"]
    test "each commit-msg refusal ends with the fix line of its key, each warning prints it", %{
      tmp_dir: root
    } do
      fixture(root)

      cases = [
        {"\n\n", ["--cleanup=verbatim"], "commit_msg.subject_empty"},
        {"Fix the parser\n\nName the \u{043F}\u{0430}\u{0440}\u{0441}\u{0435}\u{0440} here.\n",
         [], "commit_msg.cyrillic"},
        {"Fix the parser\n\nApproved-By: person\n", [], "commit_msg.approved_by_by_hand"}
      ]

      for {typed, flags, key} <- cases do
        assert {out, 1} = commit(root, typed, flags), "#{key} was not refused"
        assert last_line(out) == Gatehouse.Refusal.fix(key), "#{key}:\n#{out}"
      end

      for {typed, key} <- @warned do
        {out, status} = commit(root, typed)
        assert status == 0, "#{key} was refused:\n#{out}"
        assert out =~ "commit-msg  warning: "
        assert out =~ Gatehouse.Refusal.fix(key), "#{key}:\n#{out}"
      end

      table =
        for key <- Gatehouse.Refusal.keys(), String.starts_with?(key, "commit_msg."), do: key

      covered =
        Enum.map(cases, &elem(&1, 2)) ++ Enum.map(@warned, &elem(&1, 1)) ++ @repaired_first

      assert Enum.sort(table) == Enum.sort(covered)
    end
  end

  describe "pre-commit" do
    # A `mix` first on the PATH that fails as a broken formatter would, so
    # each branch of the hook refuses.
    defp failing_mix(root) do
      bin = Path.join(root, "bin")
      put!(bin, "mix", "#!/bin/sh\necho \"mix: cannot format $*\" >&2\nexit 1\n")
      File.chmod!(Path.join(bin, "mix"), 0o755)
      [{"PATH", bin <> ":" <> System.get_env("PATH")}]
    end

    # A `mix` whose gate run ends with `GATE_EXIT`, as a red (1) or an
    # `environment` end (75) of `mix gatehouse.run precommit --tree`.
    defp gate_mix(root) do
      bin = Path.join(root, "gate-bin")
      put!(bin, "mix", "#!/bin/sh\necho \"gate: $*\"\nexit \"$GATE_EXIT\"\n")
      File.chmod!(Path.join(bin, "mix"), 0o755)
      [{"PATH", bin <> ":" <> System.get_env("PATH")}]
    end

    defp commit_actor(root, env) do
      System.cmd("git", @author ++ ["commit", "-q", "-m", "Change the fixture"],
        cd: root,
        env: [{"GATEHOUSE_ACTOR", "orchestrator"}, {"GATEHOUSE_IN_HOOK", nil} | env],
        stderr_to_stdout: true
      )
    end

    defp commit_elixir(root, env) do
      System.cmd("git", @author ++ ["commit", "-q", "-m", "Change the fixture"],
        cd: root,
        env: [{"GATEHOUSE_ACTOR", nil} | env],
        stderr_to_stdout: true
      )
    end

    @tag subject: "verification/FR-1102/S2"
    test "each pre-commit refusal ends with the fix line of its key", %{tmp_dir: root} do
      env = failing_mix(root)

      clean = fixture(Path.join(root, "clean"))
      put!(clean, "lib/b.ex", "defmodule B do\nend\n")
      git!(clean, ["add", "lib/b.ex"])

      for {repo, key} <- [
            {clean, "pre_commit.format_failed"}
          ] do
        assert {out, 1} = commit_elixir(repo, env), "#{key} was not refused"
        assert last_line(out) == Gatehouse.Refusal.fix(key), "#{key}:\n#{out}"
      end

      # testing/FR-1344: an actor's commit is judged by the gate; a red and an
      # `environment` end each refuse it with their own fix line.
      gate = fixture(Path.join(root, "gate"))
      put!(gate, "mix.exs", "")
      git!(gate, ["switch", "-q", "-c", "lane/gate"])

      for {code, key} <- [{"1", "pre_commit.gate_red"}, {"75", "pre_commit.gate_environment"}] do
        put!(gate, "notes.txt", key)
        git!(gate, ["add", "-A"])
        env = [{"GATE_EXIT", code} | gate_mix(root)]
        assert {out, status} = commit_actor(gate, env), "#{key} was not refused"
        assert status != 0, "#{key}:\n#{out}"
        assert last_line(out) == Gatehouse.Refusal.fix(key), "#{key}:\n#{out}"
      end

      # pre_commit.build_lock ends testing/FR-2142/S2 in githooks_pre_commit_test.exs.
      table =
        for key <- Gatehouse.Refusal.keys(), String.starts_with?(key, "pre_commit."), do: key

      assert Enum.sort(table) ==
               ~w(pre_commit.base_branch pre_commit.build_lock pre_commit.format_failed
                  pre_commit.gate_environment pre_commit.gate_red)
    end
  end
end
