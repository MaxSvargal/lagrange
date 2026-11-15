defmodule LagrangeHost.LagrangeServeSitesScriptTest do
  @moduledoc "`deployment/FR-400`: `lagrange-serve-sites DIR KEEP...` prunes only the sites the role wrote."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.package_roles(), "loop_host/files/lagrange-serve-sites")
  @header "# Written by the loop_host role (deployment/FR-345); a hand edit is restored.\n"

  defp sites(tmp, files) do
    dir = Path.join(tmp, "serve")
    File.mkdir_p!(dir)
    for {name, text} <- files, do: File.write!(Path.join(dir, name), text)
    dir
  end

  defp run(dir, keep, env \\ []) do
    System.cmd(@script, [dir | keep], env: env, stderr_to_stdout: true)
  end

  describe "deployment/FR-400/S1" do
    @describetag scenario: "deployment/FR-400/S1"
    @describetag subject: "deployment/FR-400/S1"

    test "a hand-made site survives", %{tmp_dir: tmp} do
      dir =
        sites(tmp, [
          {"shop.caddy", @header <> "shop.example.test {\n}\n"},
          {"old.example.test.caddy", "old.example.test {\n\tfile_server\n}\n"}
        ])

      assert {out, 0} = run(dir, [])

      assert String.split(out, "\n", trim: true) |> Enum.sort() ==
               ["kept-foreign #{dir}/old.example.test.caddy", "removed #{dir}/shop.caddy"]

      refute File.exists?(Path.join(dir, "shop.caddy"))
      assert File.read!(Path.join(dir, "old.example.test.caddy")) =~ "file_server"
    end

    test "a header that is not on the first line does not make a file the role's",
         %{tmp_dir: tmp} do
      dir = sites(tmp, [{"mine.caddy", "# mine\n" <> @header}])
      assert {out, 0} = run(dir, [])
      assert out =~ "kept-foreign"
      assert File.exists?(Path.join(dir, "mine.caddy"))
    end

    test "a dry run names what it would remove and removes nothing", %{tmp_dir: tmp} do
      dir = sites(tmp, [{"shop.caddy", @header}])
      assert {out, 0} = run(dir, [], [{"LAGRANGE_SERVE_SITES_DRY", "1"}])
      assert out =~ "removed #{dir}/shop.caddy"
      assert File.exists?(Path.join(dir, "shop.caddy"))
    end

    test "other files and a missing directory are left alone", %{tmp_dir: tmp} do
      dir = sites(tmp, [{"a.caddy.pre-adopt", "text\n"}, {"notes.txt", "x\n"}])
      assert {"", 0} = run(dir, [])
      assert File.exists?(Path.join(dir, "a.caddy.pre-adopt"))
      assert {"", 0} = run(Path.join(tmp, "absent"), [])
    end
  end

  describe "deployment/FR-400/S2" do
    @describetag scenario: "deployment/FR-400/S2"
    @describetag subject: "deployment/FR-400/S2"

    test "a current row's site is not pruned", %{tmp_dir: tmp} do
      dir = sites(tmp, [{"shop.caddy", @header}])
      assert {"", 0} = run(dir, ["shop"])
      assert File.exists?(Path.join(dir, "shop.caddy"))
    end
  end
end
