defmodule Axonn.ModelAccess.ToolchainRealPathTest do
  @moduledoc """
  A toolchain candidate reached through a symlink is judged, and named, by
  where it actually is.

  ⚠️ Why this is its own module. MEASURED 2026-09-21: replacing the resolver's
  link resolution with a bare `Path.expand/1` left all 409 tests under
  `test/axonn/model_access`, the driver test and the change's contract graders
  green. The S2 grader compares the refused directory by INODE, which is the
  same for a link and its target, so it cannot tell a resolved answer from an
  unresolved one. The host candidate that IS a link, `/var/db/xcode_select_link`,
  happens to be refused either way on the host that measured it, because
  `File.stat/1` follows the link.

  What the unresolved answer costs is the grant: the confinement profile matches
  a subpath against the real path a process opens, so granting the link's own
  path would grant nothing the child can reach.
  """

  use ExUnit.Case, async: true
  # guards: c967d7ef6, a symlinked toolchain was judged and named by its link

  alias Axonn.ModelAccess.Cli.Launch

  setup do
    permit = Path.join(System.tmp_dir!(), "toolchain-link-#{System.unique_integer([:positive])}")
    target = Path.join(permit, "toolchain")
    File.mkdir_p!(Path.join(target, "usr/bin"))
    File.write!(Path.join(target, "usr/bin/git"), "#!/bin/sh\nexit 0\n")

    link = Path.join(permit, "toolchain_link")
    :ok = File.ln_s(target, link)
    on_exit(fn -> File.rm_rf!(permit) end)

    %{permit: permit, link: link}
  end

  @tag subject: "Axonn.ModelAccess.Cli.Launch/candidate-reached-through-symlink-named"
  test "a candidate reached through a symlink is named by its target, not the link",
       %{permit: permit, link: link} do
    # The candidate handed to the resolver really is a link.
    assert {:ok, %File.Stat{type: :symlink}} = File.lstat(link)

    # The tree is the run's own, so it is refused; the refusal names the directory.
    assert {:error, {:writable, named}} = Launch.host_toolchain(permit, [link])

    refute named == link
    assert {:ok, %File.Stat{type: :directory}} = File.lstat(named)
  end
end
