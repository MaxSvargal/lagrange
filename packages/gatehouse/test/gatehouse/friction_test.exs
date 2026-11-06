defmodule Gatehouse.FrictionTest do
  # protects: a refused commit appends one friction row with no refused text, and an unwritable ledger changes no refusal (verification/FR-1106)
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  @moduletag :tmp_dir

  @workspace Path.expand("../../../..", __DIR__)
  @shipped Path.expand("../../priv/githooks", __DIR__)
  @hook ".githooks/commit-msg"
  @patch "openspec/changes/count-every-refusal-an-agent-meets/patches/commit-msg-friction.patch"
  @author ["-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false"]

  # Lagrange's commit-msg hook calls the shipped helper; until a person applies
  # the change's patch to the read-only `.githooks/`, the fixture applies it to
  # its own copy, so the test grades the hook as it will run.
  defp hooked_repo!(root) do
    repo!(root, %{"README" => "base\n"})
    git!(root, ["checkout", "-q", "-b", "lane"])

    hook = File.read!(Path.join(@workspace, @hook))
    put!(root, @hook, hook)

    unless hook =~ "friction-record" do
      patch = Path.join(@workspace, @patch)
      assert File.regular?(patch), "neither #{@hook} nor #{@patch} records a refusal"
      git!(root, ["apply", "--include=#{@hook}", patch])
    end

    File.chmod!(Path.join(root, @hook), 0o755)
    File.mkdir_p!(Path.join(root, "packages/gatehouse/priv"))
    {:ok, _} = File.cp_r(@shipped, Path.join(root, "packages/gatehouse/priv/githooks"))
    git!(root, ["config", "core.hooksPath", ".githooks"])
    root
  end

  defp commit(root, subject) do
    File.write!(Path.join(root, "README"), subject)
    git!(root, ["add", "README"])

    System.cmd("git", @author ++ ["commit", "-q", "-m", subject],
      cd: root,
      stderr_to_stdout: true
    )
  end

  defp ledger(root), do: Path.join(root, ".git/gatehouse/friction.tsv")

  defp ledger_rows(root) do
    case File.read(ledger(root)) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&String.split(&1, "\t"))
      {:error, :enoent} -> []
    end
  end

  @tag subject: "verification/FR-1106/S1"
  test "a refused commit appends one row naming its source, branch and head, not its subject",
       %{tmp_dir: root} do
    hooked_repo!(root)
    head = git!(root, ~w(rev-parse --short HEAD)) |> String.trim()

    {out, status} = commit(root, "WIP zebra quokka")

    assert status == 1
    assert out =~ "subject is a placeholder"

    assert [[time, "commit-msg", key, "lane", ^head, fix]] = ledger_rows(root)
    assert {:ok, _, _} = DateTime.from_iso8601(time)
    assert key == "commit-msg:subject_placeholder"
    assert fix != ""

    text = File.read!(ledger(root))
    refute text =~ "zebra"
    refute text =~ "quokka"
    refute text =~ "WIP"

    assert [%{source: "commit-msg", branch: "lane", head: ^head}] =
             Gatehouse.Friction.rows([text])
  end

  @tag subject: "verification/FR-1106/S3"
  test "an unwritable ledger leaves the refusal's output and status as they were",
       %{tmp_dir: root} do
    hooked_repo!(root)

    writable = commit(root, "WIP the first try")
    assert {_, 1} = writable
    assert length(ledger_rows(root)) == 1

    dir = Path.dirname(ledger(root))
    File.chmod!(ledger(root), 0o444)
    File.chmod!(dir, 0o555)
    on_exit(fn -> File.chmod(dir, 0o755) end)

    assert commit(root, "WIP the first try") == writable
    assert length(ledger_rows(root)) == 1

    File.chmod!(dir, 0o755)
    File.rm_rf!(dir)
    File.write!(dir, "a file where the directory was")

    assert commit(root, "WIP the first try") == writable
  end

  @tag subject: "verification/FR-1106/S3"
  test "the Elixir writer prints a failed write and returns :ok", %{tmp_dir: root} do
    repo!(root, %{"README" => "base\n"})
    File.write!(Path.join(root, ".git/gatehouse"), "not a directory")

    assert Gatehouse.Friction.record(root, "approve", {"k", "fix it"}) == :ok
    assert_received {:mix_shell, :error, ["friction ledger not written: " <> _]}
  end
end
