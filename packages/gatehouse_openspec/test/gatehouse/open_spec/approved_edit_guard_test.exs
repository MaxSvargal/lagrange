defmodule Gatehouse.OpenSpec.ApprovedEditGuardTest do
  # protects: a pushed draft branch may not edit the proposal, design or
  # specs of a change the remote's main holds as anything but a draft, for
  # every actor; its own new change and another change's tasks pass
  # (verification/FR-1429).
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ApprovedEdits

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @hooks Path.expand("../gatehouse/priv/githooks")

  # The `mix` the shipped hook execs: holds no recorded verdict, records its
  # argv and what the hook handed the check.
  @mix """
  #!/bin/sh
  [ "$1" = gatehouse.passed ] && exit 1
  echo "$* draft=[$GATEHOUSE_PUSH_DRAFT] remote=[$GATEHOUSE_PUSH_REMOTE]" >> "$(dirname "$0")/mix.log"
  exit 0
  """

  # A remote whose main holds the approved change `a`, and a clone of it
  # with the shipped hooks.
  defp remote!(dir) do
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)
    git_init(seed)
    config(seed, [])
    put(seed, "openspec/changes/a/.openspec.yaml", "status: approved\n")
    put(seed, "openspec/changes/a/proposal.md", "## Why\n\nA.\n")
    put(seed, "openspec/changes/a/design.md", "## Context\n\nA.\n")
    put(seed, "openspec/changes/a/specs/testing/spec.md", "## ADDED Requirements\n")
    put(seed, "openspec/changes/a/tasks.md", "- [ ] 1.1 One\n")
    commit(seed, "a")

    remote = Path.join(dir, "remote.git")
    {_, 0} = System.cmd("git", ["clone", "-q", "--bare", seed, remote], stderr_to_stdout: true)

    clone = Path.join(dir, "clone")
    {_, 0} = System.cmd("git", ["clone", "-q", remote, clone], stderr_to_stdout: true)
    git(clone, ~w(config user.email t@example.com))
    git(clone, ~w(config user.name t))
    git(clone, ~w(config commit.gpgsign false))
    git(clone, ["config", "core.hooksPath", @hooks])

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @mix)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    clone
  end

  defp branch!(clone, name, files) do
    git(clone, ["checkout", "-q", "-b", name])
    for {path, body} <- files, do: put(clone, path, body)
    commit(clone, name)
  end

  # Pushes `name` through the shipped pre-push hook with GATEHOUSE_ACTOR
  # unset, then runs the check on what the hook handed `mix openspec.check`.
  defp push!(dir, clone, name) do
    {out, status} =
      System.cmd("git", ["push", "-q", "origin", name],
        cd: clone,
        env: [
          {"GATEHOUSE_ACTOR", nil},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        ],
        stderr_to_stdout: true
      )

    assert status == 0, out
    [line] = dir |> Path.join("bin/mix.log") |> File.read!() |> String.split("\n", trim: true)
    [_, draft, remote] = Regex.run(~r/^openspec\.check draft=\[(.*)\] remote=\[(.*)\]$/, line)

    Gatehouse.Config.put_scoped(:env, %{
      "GATEHOUSE_PUSH_DRAFT" => draft,
      "GATEHOUSE_PUSH_REMOTE" => remote,
      "GATEHOUSE_ACTOR" => nil
    })

    {draft, ApprovedEdits.findings(clone)}
  end

  @tag scenario: "verification/FR-1429/S1"
  test "a draft branch that edits an approved proposal is refused", %{tmp_dir: dir} do
    clone = remote!(dir)

    branch!(clone, "draft/x", %{
      "openspec/changes/a/proposal.md" => "## Why\n\nA, rewritten.\n",
      "openspec/changes/b/.openspec.yaml" => "status: draft\n",
      "openspec/changes/b/proposal.md" => "## Why\n\nB.\n"
    })

    {draft, findings} = push!(dir, clone, "draft/x")

    assert draft =~ ~r/^[0-9a-f]{40}$/
    assert [message] = messages(findings)
    assert message =~ "`a`"
    assert message =~ "approved"
    assert message =~ "openspec/changes/a/proposal.md"
    assert message =~ "new draft change"
    assert Gatehouse.Check.blocking?(ApprovedEdits)
  end

  @tag scenario: "verification/FR-1429/S2"
  test "specs and design are covered", %{tmp_dir: dir} do
    clone = remote!(dir)

    branch!(clone, "draft/y", %{
      "openspec/changes/a/specs/testing/spec.md" => "## ADDED Requirements\n\nMore.\n",
      "openspec/changes/a/design.md" => "## Context\n\nMore.\n"
    })

    {_draft, findings} = push!(dir, clone, "draft/y")

    assert [message] = messages(findings)
    assert message =~ "openspec/changes/a/specs/testing/spec.md"
    assert message =~ "openspec/changes/a/design.md"
  end

  @tag scenario: "verification/FR-1429/S3"
  test "a draft's own files and an approved change's tasks pass", %{tmp_dir: dir} do
    clone = remote!(dir)

    branch!(clone, "draft/z", %{
      "openspec/changes/a/tasks.md" => "- [ ] 1.1 One\n- [ ] 1.2 Two\n",
      "openspec/changes/b/.openspec.yaml" => "status: draft\n",
      "openspec/changes/b/proposal.md" => "## Why\n\nB.\n"
    })

    assert {_draft, []} = push!(dir, clone, "draft/z")
  end

  @tag scenario: "verification/FR-1429/S1"
  test "a branch that flips the status to draft is still refused", %{tmp_dir: dir} do
    clone = remote!(dir)

    branch!(clone, "draft/w", %{
      "openspec/changes/a/.openspec.yaml" => "status: draft\n",
      "openspec/changes/a/proposal.md" => "## Why\n\nA, rewritten.\n"
    })

    {_draft, findings} = push!(dir, clone, "draft/w")

    assert [message] = messages(findings)
    assert message =~ "approved"
  end

  test "a branch outside draft/ hands the check no draft head", %{tmp_dir: dir} do
    clone = remote!(dir)
    branch!(clone, "lane/x", %{"openspec/changes/a/proposal.md" => "## Why\n\nA2.\n"})

    assert {"", []} = push!(dir, clone, "lane/x")
  end
end
