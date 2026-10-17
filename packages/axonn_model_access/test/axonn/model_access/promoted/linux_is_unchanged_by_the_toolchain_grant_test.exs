# on 2026-09-21, when the change was archived.

defmodule Promoted.LinuxIsUnchangedByTheToolchainGrantTest do
  @moduledoc """
  `{#model-access/FR-022/S1}` from the other side -- the change's task 2.4: a
  host whose program directories hold the programs themselves, rather than
  stubs, gets nothing new.

  ⚠️ Asserted against a TEMPORARY DIRECTORY TREE, not against the host. The
  production hosts are Linux and this one is darwin, so a grader that measured
  `:os.type()` would assert nothing on the machine it runs on and would be
  claiming a result it cannot see. Driving the resolver against a tree with no
  candidate present is the same question with an answer this host can give: no
  candidate, no grant, no PATH change, and the pinned environment byte-identical
  to what it was before this change.

  The resolver takes no branch on the operating system -- see the change's task
  2.2, which greps for one.
  """

  use ExUnit.Case, async: true

  alias Axonn.ModelAccess.Cli.Env
  alias Axonn.ModelAccess.Cli.Launch

  @pinned_path "/usr/bin:/bin:/usr/sbin:/sbin"

  setup do
    permit = Path.join(System.tmp_dir!(), "fr022-linux-#{System.unique_integer([:positive])}")
    File.mkdir_p!(permit)
    on_exit(fn -> File.rm_rf!(permit) end)
    %{permit: permit, absent: [Path.join(permit, "nowhere"), Path.join(permit, "also-nowhere")]}
  end

  describe "a host with no separate toolchain is unchanged (task 2.4)" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/resolver-refuses-rather-than-inventing"
    test "the resolver refuses rather than inventing one", %{permit: permit, absent: absent} do
      assert {:error, :no_toolchain} = Launch.host_toolchain(permit, absent)
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/candidate-that-exists-but-carries"
    test "a candidate that exists but carries no tools is not a toolchain", %{permit: permit} do
      empty = Path.join(permit, "empty-toolchain")
      File.mkdir_p!(Path.join(empty, "usr/bin"))

      assert {:error, :no_toolchain} = Launch.host_toolchain(permit, [empty])
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/options-add-no-extra-subpath"
    test "the options add no extra subpath", %{permit: permit, absent: absent} do
      assert Launch.toolchain_grants(permit, absent) == []

      assert Keyword.fetch!(Launch.confinement_opts(permit, [], absent), :permit_extra_subpaths) ==
               Keyword.fetch!(Launch.confinement_opts(permit, [], []), :permit_extra_subpaths)
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/caller-own-extra-paths-still"
    test "a caller's own extra paths still reach the options", %{permit: permit, absent: absent} do
      extra = Path.join(permit, "workspace")

      assert extra in Keyword.fetch!(
               Launch.confinement_opts(permit, [extra], absent),
               :permit_extra_subpaths
             )
    end

    @tag subject: "Axonn.ModelAccess.Cli.Env/path-is-exactly-pinned-one"
    test "PATH is exactly the pinned one", %{permit: permit} do
      env = Env.pinned_env(home: permit, toolchain: nil)
      assert List.keyfind(env, "PATH", 0) == {"PATH", @pinned_path}
    end
  end
end
