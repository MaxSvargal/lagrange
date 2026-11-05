defmodule Ops.UpgraderCoversTest do
  @moduledoc """
  The framework's upgraders name the snapshot rows they rewrite, so the
  window and the dry run read them (`platform/FR-100`, `platform/FR-101`).
  """
  # guards: platform/FR-101
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface.Api

  @kernel Path.expand("../../packages/lagrange_kernel", __DIR__)

  @tag subject: "platform/FR-101/upgraders-declare-what-they-cover"
  test "the kernel's renames name the rows they rewrite" do
    covered = Api.covered(@kernel)

    assert "fun Lagrange.Engine.signal/4" in covered
    assert "module Lagrange.Effects.Outbox" in covered
    assert Enum.all?(covered, &(&1 =~ ~r/\A(module|fun|callback|dsl|event|task) /))
  end
end
