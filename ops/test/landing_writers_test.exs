defmodule Ops.LandingWritersTest do
  @moduledoc """
  `coding-loop/FR-10391`: every code that writes `main` or `green` on a
  remote or the base runs `Gatehouse.Landing.checks/2` on what it lands, or
  is a named exception with its reason.
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-10391

  @root Path.expand("../..", __DIR__)
  @writes ~r{:refs/heads/(main|green|#\{base\})|HEAD:(refs/heads/)?(main|green)\b|:refs/heads/" <> base|"update-ref", "refs/heads/" <> base}
  @checks ~r/Gatehouse\.Landing\.checks|Gatehouse\.Landing,|Steps\.landing/
  @exceptions %{
    "packages/lagrange_loop/lib/lagrange/loop/train.ex" =>
      "pushes main only to a merge the land queue made after Steps.landing",
    "packages/lagrange_host/lib/lagrange_host/source.ex" =>
      "a mirror's fetch refspec from its upstream, no landing",
    "packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-deps-refresh" =>
      "a deps refresh commit with no code change",
    "packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq" =>
      "open: trainq hotfix pushes with no landing check",
    "ops/lib/land.ex" => "open: mix lagrange.land prints the push; its land tree runs mix check",
    "ops/lib/land_batch.ex" => "open: the orchestrator's batch landing runs mix check first",
    "ops/lib/ship.ex" => "open: mix lagrange.ship compiles each branch and queues the check after"
  }

  @tag scenario: "coding-loop/FR-10391/S1"
  test "each writer of main or green runs the landing checks or is a named exception" do
    {out, 0} =
      System.cmd(
        "git",
        [
          "ls-files",
          "--",
          "packages/*/lib/**.ex",
          "ops/lib/**.ex",
          "packages/lagrange_host/priv/ansible/roles/loop_host/files/*"
        ],
        cd: @root
      )

    writers =
      for file <- String.split(out, "\n", trim: true),
          text = File.read!(Path.join(@root, file)),
          Regex.match?(@writes, text),
          do: {file, text}

    unchecked = for {file, text} <- writers, not Regex.match?(@checks, text), do: file

    assert unchecked -- Map.keys(@exceptions) == []
    assert Map.keys(@exceptions) -- unchecked == []
    assert "packages/lagrange_loop/lib/lagrange/loop/land.ex" in Enum.map(writers, &elem(&1, 0))
  end
end
