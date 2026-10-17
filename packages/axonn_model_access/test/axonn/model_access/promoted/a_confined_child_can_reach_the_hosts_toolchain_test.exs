# on 2026-09-21, when the change was archived.

defmodule Promoted.AConfinedChildCanReachTheHostsToolchainTest do
  @moduledoc """
  `{#model-access/FR-022/S1}` -- a confined child can reach the host's toolchain.

  Two halves, and both are needed: the confinement has to GRANT the directory
  that carries the tools, and the child's own lookup has to FIND it ahead of the
  stub in `/usr/bin`. Granting without the lookup leaves the stub first and the
  child still executes it; the lookup without the grant names a path the profile
  denies. Either alone reproduces the owner's report.

  ⚠️ **Decidable on any host, including one with no toolchain at all.** The rule
  is graded against `/`, which is root-owned and carries `usr/bin` full of
  regular files on every host this suite runs on -- so the resolver's own
  criteria are exercised without depending on Xcode being installed. The host's
  own answer is then asserted in both directions: where the host offers a
  toolchain the options and the `PATH` carry it, and where it offers none they
  are exactly what they were before this change.
  """

  use ExUnit.Case, async: true

  alias Axonn.ModelAccess.Cli.Env
  alias Axonn.ModelAccess.Cli.Launch

  @pinned_path "/usr/bin:/bin:/usr/sbin:/sbin"

  setup do
    permit = Path.join(System.tmp_dir!(), "fr022-s1-#{System.unique_integer([:positive])}")
    File.mkdir_p!(permit)
    on_exit(fn -> File.rm_rf!(permit) end)
    %{permit: permit}
  end

  describe "the toolchain the platform grants" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/directory-another-identity-owns-and"
    test "a directory another identity owns and that carries tools is resolved", %{permit: permit} do
      # The criteria this asserts are real properties of `/` on this host, not
      # assumptions.
      assert File.regular?("/usr/bin/env"), "`/usr/bin` must carry regular files"
      assert File.stat!("/").uid != File.stat!(permit).uid, "`/` must belong to another identity"

      assert {:ok, "/"} = Launch.host_toolchain(permit, ["/"])
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/what-options-add-is-resolved"
    test "what the options add is the resolved toolchain", %{permit: permit} do
      opts = Launch.confinement_opts(permit, [], ["/"])

      assert "/" in Keyword.fetch!(opts, :permit_extra_subpaths)
      assert Keyword.fetch!(opts, :permit_path) == permit
    end
  end

  describe "the child's own lookup" do
    @tag subject: "Axonn.ModelAccess.Cli.Env/toolchain-precedes-usr-bin-on"
    test "the toolchain precedes `/usr/bin` on the pinned PATH", %{permit: permit} do
      path =
        [home: permit, toolchain: "/opt/toolchain"]
        |> Env.pinned_env()
        |> List.keyfind("PATH", 0)
        |> elem(1)

      entries = String.split(path, ":")

      assert hd(entries) == "/opt/toolchain/usr/bin"

      # Prepended, never substituted: everything the platform pinned before is
      # still on the path, in its own order.
      assert Enum.slice(entries, 1..-1//1) == String.split(@pinned_path, ":")
    end

    @tag subject: "Axonn.ModelAccess.Cli.Env/host-that-offers-no-toolchain"
    test "a host that offers no toolchain pins exactly the PATH it pinned before", %{
      permit: permit
    } do
      path =
        [home: permit, toolchain: nil]
        |> Env.pinned_env()
        |> List.keyfind("PATH", 0)
        |> elem(1)

      assert path == @pinned_path
    end
  end

  describe "this host, whichever kind it is" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/grant-and-lookup-agree-with"
    test "the grant and the lookup agree with the resolver's answer", %{permit: permit} do
      grants =
        permit
        |> Launch.confinement_opts()
        |> Keyword.fetch!(:permit_extra_subpaths)

      path =
        [home: permit]
        |> Env.pinned_env()
        |> List.keyfind("PATH", 0)
        |> elem(1)

      case Launch.host_toolchain(permit) do
        {:ok, dir} ->
          assert dir in grants
          assert String.starts_with?(path, Path.join(dir, "usr/bin") <> ":")

        {:error, :no_toolchain} ->
          assert path == @pinned_path
          assert grants == Launch.permit_extra_subpaths(permit)
      end
    end
  end
end
