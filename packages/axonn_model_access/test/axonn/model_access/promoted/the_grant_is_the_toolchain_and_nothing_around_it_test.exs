# on 2026-09-21, when the change was archived.

defmodule Promoted.TheGrantIsTheToolchainAndNothingAroundItTest do
  @moduledoc """
  `{#model-access/FR-022/S3}` -- what the confinement options add is the
  toolchain directory itself: not its parent, not `/Library`, not
  `/Applications`, not a sibling of it.

  The mirror of this is `Promoted.NothingOutsideTheToolchainIsGrantedTest`,
  which asserts what is NOT granted. They are one
  composition read from two sides and are kept in two files because the oracle
  grades a scenario by the file its tag lives in.

  ⚠️ `/` is used as the candidate wherever a toolchain must certainly resolve:
  it is the one directory every host has that satisfies both halves of the gate
  -- it carries `usr/bin` with regular files in it, and it is owned by root
  rather than by the identity the child runs as. That keeps the assertion about
  the RULE rather than about whether this particular laptop has command-line
  tools installed.
  """

  use ExUnit.Case, async: true

  alias Axonn.ModelAccess.Cli.Launch

  setup do
    permit = Path.join(System.tmp_dir!(), "fr022-s3-#{System.unique_integer([:positive])}")
    File.mkdir_p!(permit)
    on_exit(fn -> File.rm_rf!(permit) end)
    %{permit: permit}
  end

  describe "the grant is the toolchain and nothing around it (`model-access/FR-022/S3`)" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/what-options-add-is-directory"
    test "what the options add is the directory itself", %{permit: permit} do
      assert {:ok, "/"} = Launch.host_toolchain(permit, ["/"])
      assert Launch.toolchain_grants(permit, ["/"]) == ["/"]

      subpaths =
        Keyword.fetch!(Launch.confinement_opts(permit, [], ["/"]), :permit_extra_subpaths)

      assert "/" in subpaths
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/deeper-candidate-is-granted-at"
    test "a deeper candidate is granted at its own depth, not at its parent's", %{permit: permit} do
      # A real, root-owned toolchain two levels down, if this host has one: the
      # granted string must be that directory exactly.
      for dir <- Launch.toolchain_grants(permit, Launch.toolchain_candidates()) do
        assert File.dir?(Path.join(dir, "usr/bin"))
        refute dir == Path.dirname(dir)
      end
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/neither-parent-nor-sibling-of"
    test "neither a parent nor a sibling of the toolchain is granted", %{permit: permit} do
      granted = Launch.toolchain_grants(permit, Launch.toolchain_candidates())

      for dir <- granted do
        parent = Path.dirname(dir)
        refute parent in granted
        refute Path.dirname(parent) in granted

        for sibling <- File.ls!(parent) do
          candidate = Path.join(parent, sibling)
          assert candidate == dir or candidate not in granted
        end
      end
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/at-most-one-toolchain-is"
    test "at most one toolchain is granted", %{permit: permit} do
      assert length(Launch.toolchain_grants(permit, Launch.toolchain_candidates())) <= 1
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/caller-own-extra-paths-are"
    test "the caller's own extra paths are untouched by the grant", %{permit: permit} do
      workspace = Path.join(permit, "workspace")

      subpaths =
        Keyword.fetch!(
          Launch.confinement_opts(permit, [workspace], ["/"]),
          :permit_extra_subpaths
        )

      assert workspace in subpaths
      assert "/" in subpaths
    end
  end
end
