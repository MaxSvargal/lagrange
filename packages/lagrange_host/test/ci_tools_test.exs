defmodule LagrangeHost.CiToolsTest do
  @moduledoc "`deployment/FR-004`: the escrow tests' tools come from the toolchain CI installs."
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)

  test "the gate installs mise's tools, which pin sops and age" do
    assert File.read!(Path.join(@root, "ci/gate.gitlab-ci.yml")) =~ "- mise install"

    mise = File.read!(Path.join(@root, "mise.toml"))

    assert mise =~ ~r/^sops = "\d+\.\d+\.\d+"$/m
    assert mise =~ ~r/^age = "\d+\.\d+\.\d+"$/m
  end
end
