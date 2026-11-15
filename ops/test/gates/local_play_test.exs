defmodule Ops.LocalPlayGateTest do
  @moduledoc """
  A test that runs Ansible on the machine that runs the suite runs every
  module as the developer, on the real host. The one door is
  `LagrangeHost.LocalPlay.cmd/2`; this fails the suite for any test that
  reaches `uvx` or `ansible-playbook` another way.
  """
  # guards: packages/*/test, no test runs a play on the real host except through LocalPlay
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @root Path.expand("../../..", __DIR__)
  @direct ~r/System\.cmd\(\s*"(uvx|ansible|ansible-playbook)"|Port\.open\(\{:spawn_executable[^)]*uvx/

  # Files git lists, so a tree an install drops into the checkout (and
  # `.gitignore` keeps out) is not read. Listed and read once for the module,
  # each file raw: a read through the one file server queues behind every
  # other test of a loaded suite.
  setup_all do
    tests =
      for rel <- Gatehouse.SourceRules.listed(@root, "packages/*/test/**/*.exs", excluded: true),
          path = Path.join(@root, rel),
          {:ok, text} = :file.read_file(path, [:raw]),
          do: {path, text}

    %{tests: tests}
  end

  test "no test runs uvx or Ansible except through LagrangeHost.LocalPlay", %{tests: tests} do
    offenders =
      for {path, text} <- tests,
          text =~ @direct,
          do: Path.relative_to(path, @root)

    assert offenders == [],
           "run local plays with LagrangeHost.LocalPlay.cmd/2, not System.cmd: #{inspect(offenders)}"
  end

  test "the gate sees a direct call" do
    assert ~s|System.cmd("uvx", args)| =~ @direct
    assert ~s|System.cmd(\n  "ansible-playbook", args)| =~ @direct
    refute "LagrangeHost.LocalPlay.cmd(args)" =~ @direct
  end

  test "no test file inventories the real host as local outside LocalPlay's callers", %{
    tests: tests
  } do
    # A play against `localhost` is a play on this machine. Each test file that
    # writes one must run it through LocalPlay.
    offenders =
      for {path, text} <- tests,
          text =~ ~r/hosts: ["']?localhost|ansible_connection[:=] ?local/,
          not String.contains?(text, "LocalPlay.cmd"),
          do: Path.relative_to(path, @root)

    # These write a localhost inventory as a string a unit under test parses
    # and never run it: they hold no play on this machine.
    assert offenders -- allowed() == [], inspect(offenders -- allowed())
  end

  defp allowed, do: []

  @host "packages/lagrange_host"
  @play ~r/LocalPlay\.(cmd|run)\(/

  defp untagged(files) do
    for {path, text} <- files,
        text =~ @play,
        not LagrangeTestKit.Lanes.tagged?(text, :local_play),
        do: path
  end

  @tag scenario: "testing/FR-1188/S3"
  test "testing/FR-1188/S3 a package test that runs a play carries :local_play" do
    files =
      for rel <-
            Gatehouse.SourceRules.listed(@root, "packages/*/test/**/*_test.exs", excluded: true),
          do: {rel, File.read!(Path.join(@root, rel))}

    assert untagged(files) == [], "tag these @moduletag :local_play: #{inspect(untagged(files))}"
  end

  @tag scenario: "testing/FR-1188/S3"
  test "testing/FR-1188/S3 an untagged module calling LocalPlay is named" do
    plain = "defmodule A do\n  test \"x\", do: LocalPlay.cmd([])\nend\n"

    tagged =
      "defmodule B do\n  @moduletag :local_play\n  test \"x\", do: LocalPlay.cmd([])\nend\n"

    assert untagged([{"a_test.exs", plain}, {"b_test.exs", tagged}]) == ["a_test.exs"]
  end

  @tag scenario: "testing/FR-1188/S1"
  test "testing/FR-1188/S1 no gate lane runs a local play or a container, and both are held back" do
    gate = LagrangeTestKit.Lanes.gate([]) |> Enum.map(&elem(&1, 0))
    refute :local_play in gate
    refute :integration_docker in gate

    assert "local_play" in Ops.Lanes.held_tags()
    assert "integration_docker" in Ops.Lanes.held_tags()

    assert [
             {"tier-local_play-host", @host, ["--only", "local_play"], _},
             {"tier-local_play-hosting", "packages/lagrange_hosting", ["--only", "local_play"],
              _},
             {"tier-local_play-model_access", "packages/lagrange_model_access",
              ["--only", "local_play"], _}
           ] = for({:local_play, lane} <- LagrangeTestKit.Lanes.tiers([]), do: lane)

    helper = File.read!(Path.join([@root, @host, "test/test_helper.exs"]))
    assert helper =~ ":local_play"
  end

  test "every package holding a :local_play test has a local_play tier lane" do
    lanes =
      for {:local_play, {_name, dir, _args, _env}} <- LagrangeTestKit.Lanes.tiers([]), do: dir

    tagged =
      for rel <-
            Gatehouse.SourceRules.listed(@root, "packages/*/test/**/*_test.exs", excluded: true),
          LagrangeTestKit.Lanes.tagged?(File.read!(Path.join(@root, rel)), :local_play),
          uniq: true,
          do: rel |> Path.split() |> Enum.take(2) |> Path.join()

    assert "packages/lagrange_hosting" in tagged
    assert "packages/lagrange_model_access" in tagged
    assert tagged -- lanes == []
  end
end
