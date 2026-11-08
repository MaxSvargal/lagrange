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
  # `.gitignore` keeps out) is not read.
  defp tests do
    for rel <- Gatehouse.SourceRules.listed(@root, "packages/*/test/**/*.exs", excluded: true),
        do: Path.join(@root, rel)
  end

  test "no test runs uvx or Ansible except through LagrangeHost.LocalPlay" do
    offenders =
      for path <- tests(),
          text = File.read!(path),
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

  test "no test file inventories the real host as local outside LocalPlay's callers" do
    # A play against `localhost` is a play on this machine. Each test file that
    # writes one must run it through LocalPlay.
    offenders =
      for path <- tests(),
          text = File.read!(path),
          text =~ ~r/hosts: ["']?localhost|ansible_connection[:=] ?local/,
          not String.contains?(text, "LocalPlay.cmd"),
          do: Path.relative_to(path, @root)

    # These write a localhost inventory as a string a unit under test parses
    # and never run it: they hold no play on this machine.
    assert offenders -- allowed() == [], inspect(offenders -- allowed())
  end

  defp allowed, do: []
end
