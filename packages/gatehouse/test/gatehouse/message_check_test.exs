# protects: verification/FR-1424 a range of commits is refused when a message holds Cyrillic, naming the sha and the line
defmodule Gatehouse.MessageCheckTest do
  use ExUnit.Case, async: true

  alias Gatehouse.MessageCheck

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Built from code points so this file holds no Cyrillic.
  @russian <<0x041F::utf8, 0x0440::utf8, 0x0438::utf8, 0x0432::utf8, 0x0435::utf8, 0x0442::utf8>>

  defp git!(dir, args, env \\ []) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true, env: env)
    String.trim(out)
  end

  defp commit!(dir, message) do
    File.write!(Path.join(dir, "f#{System.unique_integer([:positive])}.txt"), message)
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", message])
    git!(dir, ["rev-parse", "HEAD"])
  end

  setup %{tmp_dir: dir} do
    git!(dir, ["init", "-q", "-b", "main"])
    git!(dir, ["config", "user.email", "t@example.invalid"])
    git!(dir, ["config", "user.name", "T"])
    File.write!(Path.join(dir, ".gatehouse.exs"), inspect(text: [cyrillic: :forbid]))
    # Old history holds Cyrillic: it must pass, only the range is judged.
    old = commit!(dir, "Old subject " <> @russian)
    git!(dir, ["update-ref", "refs/remotes/origin/main", old])
    {:ok, dir: dir, old: old}
  end

  @tag scenario: "verification/FR-1424/S1"
  test "English messages in the range pass and old history is not judged", %{dir: dir} do
    commit!(dir, "Add a thing\n\nBody line.\n\nChange: x")
    assert MessageCheck.range(dir, "origin/main..HEAD") == :ok
  end

  @tag scenario: "verification/FR-1424/S2"
  test "a Russian quote in a person trailer is refused with sha and line", %{dir: dir} do
    sha = commit!(dir, "Approve x\n\nApproved-By: person\nPerson: " <> @russian)

    assert {:error, [%{sha: ^sha, line: 4}] = found} =
             MessageCheck.range(dir, "origin/main..HEAD")

    assert MessageCheck.format(found) =~ "#{sha} line 4"
    refute MessageCheck.format(found) =~ @russian
  end

  @tag scenario: "verification/FR-1424/S3"
  test "a merge commit and a fixup are judged like any other", %{dir: dir} do
    git!(dir, ["switch", "-q", "-c", "side"])
    side = commit!(dir, "Side work")
    git!(dir, ["switch", "-q", "main"])
    commit!(dir, "Main work")
    git!(dir, ["merge", "-q", "--no-ff", "-m", "Merge side " <> @russian, "side"])
    merge = git!(dir, ["rev-parse", "HEAD"])
    fix = commit!(dir, "fixup! Side work " <> @russian)

    assert {:error, found} = MessageCheck.range(dir, "origin/main..HEAD")
    assert Enum.sort(Enum.map(found, & &1.sha)) == Enum.sort([merge, fix])
    refute side in Enum.map(found, & &1.sha)
    assert Enum.all?(found, &(&1.line == 1))
  end

  @tag scenario: "verification/FR-1424/S4"
  test "a range git cannot read fails closed", %{dir: dir} do
    assert {:error, {:git, out}} = MessageCheck.range(dir, "nosuchref..HEAD")
    assert is_binary(out)
    assert MessageCheck.format({:git, out}) =~ "could not read"
  end

  @tag scenario: "verification/FR-1424/S5"
  test "a message text is judged on its own", %{dir: dir} do
    assert MessageCheck.text("Approve x\n\nPerson: Ann\n", dir) == :ok
    assert {:error, [%{line: 3}]} = MessageCheck.text("a\n\n" <> @russian <> "\n", dir)
  end

  @tag scenario: "verification/FR-9190/S1"
  test "without cyrillic: :forbid no message is judged", %{dir: dir} do
    for setting <- [[code: :warn], :allow] do
      File.write!(Path.join(dir, ".gatehouse.exs"), inspect(text: [cyrillic: setting]))
      commit!(dir, "Subject " <> @russian)
      assert MessageCheck.range(dir, "origin/main..HEAD") == :ok
      assert MessageCheck.text("a\n\n" <> @russian <> "\n", dir) == :ok

      assert {:error, [%{rule: :approved_by_by_hand}]} =
               MessageCheck.text("a\n\nApproved-By: x", dir)
    end
  end
end
