defmodule KitTest.Examples.DatabaseSizesTest do
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Database

  @gb 1024 * 1024 * 1024

  @tag scenario: "testing/FR-906/S1"
  test "a machine-global run's own server takes a sixth of the VM, at most 1.5 GB" do
    assert %{tmpfs: tmpfs, shm: "128m"} = Database.sizes(true, 24 * @gb)
    assert tmpfs == div(3 * @gb, 2)
    assert Database.sizes(true, 6 * @gb).tmpfs == @gb

    args = Database.server_args("pg", [], 5432, Database.sizes(true, 6 * @gb))
    assert "/var/lib/postgresql:rw,size=#{@gb}" in args
    assert "128m" in args
  end

  test "the shared server keeps half the VM, at most 8 GB" do
    assert %{tmpfs: tmpfs, shm: "256m"} = Database.sizes(false, 6 * @gb)
    assert tmpfs == 3 * @gb
    assert Database.sizes(false, 64 * @gb).tmpfs == 8 * @gb
  end
end
