# on 2026-09-21, when the change was archived.

defmodule Promoted.AToolchainTheRunCouldRewriteIsRefusedTest do
  @moduledoc """
  `{#model-access/FR-022/S2}` -- a toolchain directory this run could rewrite is
  refused, and the refusal is recorded rather than replaced by a grant.

  The whole gate is an ownership test, so the tree it is asserted against has to
  be one this run OWNS: a temporary directory created here is owned by the run's
  own uid, which is exactly the shape the requirement refuses. That makes the
  test host-independent in the direction that matters -- it does not need a
  writable toolchain to exist on the host, it builds one.

  ⚠️ MEASURED 2026-09-14 on this host, which is why the gate is not theory: the
  active developer directory is `/Applications/Xcode.app/Contents/Developer`,
  uid 501 gid 20 mode 40755 -- owned by the identity the child runs as. A run
  that rewrote a binary there would have replaced a program every later run,
  and the operator's own shell, then executes. `/Library/Developer/CommandLineTools`
  is uid 0 gid 0 mode 40755 and is kept.
  """

  use ExUnit.Case, async: true

  alias Axonn.ModelAccess.Cli.Launch

  setup do
    permit = Path.join(System.tmp_dir!(), "fr022-s2-#{System.unique_integer([:positive])}")
    File.mkdir_p!(permit)
    on_exit(fn -> File.rm_rf!(permit) end)

    # A toolchain-shaped tree this run owns: it carries a regular file under
    # `usr/bin`, so it is refused for its OWNERSHIP and not for being empty.
    mine = Path.join(permit, "toolchain")
    File.mkdir_p!(Path.join(mine, "usr/bin"))
    File.write!(Path.join(mine, "usr/bin/git"), "#!/bin/sh\nexit 0\n")

    %{permit: permit, mine: mine}
  end

  describe "the ownership gate (`model-access/FR-022/S2`)" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/toolchain-run-could-rewrite-is"
    test "a toolchain the run could rewrite is not granted", %{permit: permit, mine: mine} do
      # The tree really does carry tools, and really is ours -- the gate refuses
      # it for its ownership, not for being empty or absent.
      assert File.regular?(Path.join(mine, "usr/bin/git"))
      assert File.stat!(mine).uid == File.stat!(permit).uid

      assert {:error, {:writable, refused}} = Launch.host_toolchain(permit, [mine])
      assert same_directory?(refused, mine)
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/and-refusal-is-not-replaced"
    test "and the refusal is not replaced by a fallback grant", %{permit: permit, mine: mine} do
      assert Launch.toolchain_grants(permit, [mine]) == []

      opts = Launch.confinement_opts(permit, [], [mine])
      refute mine in Keyword.fetch!(opts, :permit_extra_subpaths)
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/refusal-is-distinguishable-from-host"
    test "a refusal is distinguishable from a host that has no toolchain at all",
         %{permit: permit, mine: mine} do
      absent = Path.join(permit, "no-such-toolchain")

      assert {:error, {:writable, _dir}} = Launch.host_toolchain(permit, [mine])
      assert {:error, :no_toolchain} = Launch.host_toolchain(permit, [absent])
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/first-usable-but-refused-candidate"
    test "the first usable-but-refused candidate is the one named", %{permit: permit, mine: mine} do
      second = Path.join(permit, "toolchain2")
      File.mkdir_p!(Path.join(second, "usr/bin"))
      File.write!(Path.join(second, "usr/bin/git"), "")

      assert {:error, {:writable, refused}} = Launch.host_toolchain(permit, [mine, second])
      assert same_directory?(refused, mine)
    end
  end

  # ⚠️ Compared by inode, not by string. The resolver reports the REAL path, and
  # on darwin the temporary directory reaches it through a symlink
  # (`/var` -> `/private/var`), so `/var/folders/.../toolchain` and
  # `/private/var/folders/.../toolchain` are one directory under two names. A
  # string comparison here would fail on a resolver doing exactly what task 2.3
  # requires of it.
  defp same_directory?(left, right), do: File.stat!(left).inode == File.stat!(right).inode
end
