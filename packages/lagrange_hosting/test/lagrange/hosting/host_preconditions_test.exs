defmodule Lagrange.Hosting.HostPreconditionsTest do
  @moduledoc """
  A host whose sandbox slice is absent is refused,
  naming the slice and the role that declares it, and nothing is created.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a host missing its sandbox slice is refused before anything is created

  alias Lagrange.Hosting.HostPreconditions

  @moduletag :tmp_dir

  @tag subject: "Lagrange.Hosting.HostPreconditions.verify!/1"
  test "an absent slice names the slice and the confinement role and creates nothing",
       %{tmp_dir: root} do
    assert [%{precondition: "axonn-sandbox.slice is absent", role: "confinement"}] =
             HostPreconditions.failures(cgroup_root: root, slice: "axonn-sandbox.slice")

    error =
      assert_raise RuntimeError, fn ->
        HostPreconditions.verify!(cgroup_root: root, slice: "axonn-sandbox.slice")
      end

    assert error.message =~ "axonn-sandbox.slice is absent"
    assert error.message =~ "role confinement"
    assert File.ls!(root) == []
  end

  test "a slice without the memory controller is named", %{tmp_dir: root} do
    File.mkdir_p!(Path.join([root, "axonn.slice", "axonn-sandbox.slice"]))

    File.write!(
      Path.join([root, "axonn.slice", "axonn-sandbox.slice", "cgroup.controllers"]),
      "cpu pids\n"
    )

    assert [%{precondition: "axonn-sandbox.slice has no memory controller"}] =
             HostPreconditions.failures(cgroup_root: root, slice: "axonn-sandbox.slice")
  end

  test "a slice with the memory controller passes", %{tmp_dir: root} do
    File.mkdir_p!(Path.join([root, "axonn.slice", "axonn-sandbox.slice"]))

    File.write!(
      Path.join([root, "axonn.slice", "axonn-sandbox.slice", "cgroup.controllers"]),
      "cpu memory pids\n"
    )

    assert :ok = HostPreconditions.verify!(cgroup_root: root, slice: "axonn-sandbox.slice")
  end

  test "a slice at the root with a dashed name is not where systemd puts it", %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "axonn-sandbox.slice"))

    File.write!(
      Path.join([root, "axonn-sandbox.slice", "cgroup.controllers"]),
      "cpu memory pids\n"
    )

    assert [%{precondition: "axonn-sandbox.slice is absent"}] =
             HostPreconditions.failures(cgroup_root: root, slice: "axonn-sandbox.slice")
  end
end
