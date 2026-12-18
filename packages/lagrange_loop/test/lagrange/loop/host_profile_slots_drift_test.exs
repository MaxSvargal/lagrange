# protects: coding-loop/FR-10194 status names the host profile's slots beside its inventory row's when they differ
defmodule Lagrange.Loop.HostProfileSlotsDriftTest do
  @moduledoc """
  On 178 on 2026-12-18 the host profile held `slots: 8` while the inventory
  row said 12, and nothing showed it.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Loop.HostProfile

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp profile(dir, slots) do
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, "# inventory slots: 12\n[\n  service: :none,\n  slots: #{slots},\n]\n")
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})
    profile
  end

  @tag scenario: "coding-loop/FR-10194/S1"
  test "a profile whose slots differ from its row's is named with both", %{tmp_dir: dir} do
    line = HostProfile.slots_drift(profile(dir, 8))

    assert line =~
             "Slots: 8 in the host profile #{Path.join(dir, "loop_host.exs")}, 12 in its inventory row"

    assert HostProfile.slots_drift(profile(dir, 12)) == nil
    assert HostProfile.slots_drift(nil) == nil
  end
end
