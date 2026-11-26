defmodule Ops.LoopRehearsalRecordMergeTest do
  # protects: coding-loop/FR-961 two branches that rewrote one rehearsal.txt merge without a conflict under the repository's own .gitattributes, and loop.rehearsal judges the merged record by the merged tree of packages/lagrange_loop/lib
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @lib "packages/lagrange_loop/lib"
  @runner @lib <> "/lagrange/loop/runner.ex"
  @record "openspec/changes/c/rehearsal.txt"
  @script Path.expand("../../packages/gatehouse/priv/record_merge.exs", __DIR__)

  defp git(dir, args) do
    System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
      cd: dir,
      stderr_to_stdout: true
    )
  end

  defp git!(dir, args) do
    {out, 0} = git(dir, args)
    String.trim(out)
  end

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit!(dir, files) do
    for {rel, body} <- files, do: put!(dir, rel, body)
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", "step"])
  end

  defp rehearse!(dir, cli) do
    commit!(dir, %{@record => "cli: #{cli}\ntree: #{Ops.LoopRehearsal.tree(dir)}\n"})
  end

  # The rehearsal.txt lines of this repository's .gitattributes, and the
  # driver as `mix setup` registers it.
  defp repo!(dir) do
    attributes =
      Path.expand("../../.gitattributes", __DIR__)
      |> File.read!()
      |> String.split("\n")
      |> Enum.filter(&String.contains?(&1, "rehearsal.txt"))

    assert attributes != []
    git!(dir, ["init", "-q", "-b", "main"])
    git!(dir, ["config", "merge.record.driver", "elixir #{@script} %O %A %B %P"])

    commit!(dir, %{
      ".gitattributes" => Enum.join(attributes, "\n") <> "\n",
      @runner => "defmodule Runner, do: nil\n",
      "openspec/changes/c/tasks.md" => "- [ ] 1.1 Do\n",
      @record => "cli: 0\ntree: old\n"
    })

    dir
  end

  defp merge!(dir, branch) do
    assert {_, 0} = git(dir, ["merge", "-q", "--no-edit", branch])
    assert git!(dir, ["diff", "--name-only", "--diff-filter=U"]) == ""
    File.read!(Path.join(dir, @record))
  end

  @tag scenario: "coding-loop/FR-961/S4"
  test "a train that rehearsed the change again merges a lane's record and is fresh",
       %{tmp_dir: dir} do
    repo!(dir)
    git!(dir, ~w(switch -q -c lane))
    commit!(dir, %{"openspec/changes/c/tasks.md" => "- [x] 1.1 Do\n"})
    rehearse!(dir, "lane")
    git!(dir, ~w(switch -q main))
    commit!(dir, %{@runner => "defmodule Runner, do: :train\n"})
    rehearse!(dir, "train")

    assert merge!(dir, "lane") =~ "cli: train"
    assert Ops.LoopRehearsal.stale(dir) == []
  end

  @tag scenario: "coding-loop/FR-961/S4"
  test "a lane and a train that both changed the loop merge and the record is stale",
       %{tmp_dir: dir} do
    repo!(dir)
    git!(dir, ~w(switch -q -c lane))
    commit!(dir, %{(@lib <> "/lagrange/loop/prompt.ex") => "defmodule Prompt, do: nil\n"})
    rehearse!(dir, "lane")
    git!(dir, ~w(switch -q main))
    commit!(dir, %{@runner => "defmodule Runner, do: :train\n"})
    rehearse!(dir, "train")

    merge!(dir, "lane")
    assert Ops.LoopRehearsal.stale(dir) == ["c"]

    root = git!(dir, ~w(rev-list --max-parents=0 HEAD))
    assert {:error, message} = Ops.LoopRehearsal.run(dir, base: root, scope: :all)
    assert message =~ "run mix lagrange.loop rehearse c"
  end
end
