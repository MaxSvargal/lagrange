# on 2026-09-21, when the change was archived.

defmodule Promoted.NothingOutsideTheToolchainIsGrantedTest do
  @moduledoc """
  `{#model-access/FR-022/S7}` -- nothing this requirement does not license is
  granted: not the child's default temporary location, not the operator's home,
  not the operator's credential stores.

  The mirror of this is `Promoted.TheGrantIsTheToolchainAndNothingAroundItTest`,
  which asserts what IS granted. They are one
  composition read from two sides, and the assertion that ties them together
  lives here: every path granted outside the run's own storage must be exactly
  what the toolchain resolver returned -- so an entry added anywhere else fails
  here even if the count happens to match.

  ⚠️ The extra subpaths are asserted against the LIVE host as well as against a
  built tree. A test that only drives a temporary directory proves the function
  is well-behaved and says nothing about what this platform actually grants,
  which is the thing `FR-016` is about -- so the host's own composition is
  checked for the paths that must never appear in it.
  """

  use ExUnit.Case, async: true

  alias Axonn.ModelAccess.Cli.Launch

  setup do
    permit = Path.join(System.tmp_dir!(), "fr022-s3-#{System.unique_integer([:positive])}")
    File.mkdir_p!(permit)
    on_exit(fn -> File.rm_rf!(permit) end)
    %{permit: permit}
  end

  @forbidden ["/tmp", "/var/tmp", "/private/tmp"]

  describe "nothing outside the toolchain is granted (`model-access/FR-022/S7`)" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/no-default-temporary-location-home"
    test "no default temporary location, home, or credential store is granted", %{permit: permit} do
      subpaths = Keyword.fetch!(Launch.confinement_opts(permit), :permit_extra_subpaths)
      home = System.user_home()

      for path <- subpaths do
        refute path in @forbidden
        refute path == home
        refute path == Path.join(home, ".ssh")
        refute path == Path.join(home, ".claude")
        refute path == Path.join(home, "Library/Keychains")
      end
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/every-path-granted-outside-run"
    test "every path granted outside the run's own storage is a toolchain directory",
         %{permit: permit} do
      outside =
        permit
        |> Launch.confinement_opts()
        |> Keyword.fetch!(:permit_extra_subpaths)
        |> Enum.reject(&String.starts_with?(&1, permit))

      assert outside == Launch.toolchain_grants(permit, Launch.toolchain_candidates())
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/granted-toolchain-carries-tools-grant"
    test "a granted toolchain carries tools -- the grant is not a bare directory",
         %{permit: permit} do
      for dir <- Launch.toolchain_grants(permit, Launch.toolchain_candidates()) do
        bin = Path.join(dir, "usr/bin")
        assert File.dir?(bin)
        assert Enum.any?(File.ls!(bin), &File.regular?(Path.join(bin, &1)))
      end
    end
  end
end
