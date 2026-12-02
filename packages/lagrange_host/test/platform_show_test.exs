# protects: deployment/FR-460, `mix lagrange.platform show` prints the resolved facts of one
# repository and refuses an undeclared one naming the declared repositories
defmodule LagrangeHost.PlatformShowTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @estate """
  %{
    version: 1,
    hosts: %{
      "dev" => [address: "host.test", user: "op", prepush: [dir: "/home/op/prepush", seats: 2]]
    },
    repos: %{
      "kit" => [role: :platform, host: "dev", forward: [to: :public]],
      "shop" => [
        role: :product,
        host: "dev",
        pins: [kit: [raise: :manual]],
        forward: [never: "a person pushes"]
      ]
    }
  }
  """

  defp write(dir, name, text) do
    path = Path.join(dir, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
    path
  end

  # The estate found through a pointer, with the environment and the host copy kept out.
  defp pointed(dir) do
    home = Path.join(dir, "home")
    estate = write(dir, "estates/estate.exs", @estate)
    shop = Path.join(dir, "shop-elixir")
    File.mkdir_p!(shop)
    {_, 0} = System.cmd("git", ["init", "-q", shop])

    {_, 0} =
      System.cmd("git", ["-C", shop, "remote", "add", "server", "op@other.test:/drifted.git"])

    pointer =
      write(home, ".config/lagrange/estate.exs", inspect(estate: estate, dirs: %{"shop" => shop}))

    Gatehouse.Config.put_scoped(:env, %{
      "HOME" => home,
      "XDG_CONFIG_HOME" => nil,
      "LAGRANGE_ESTATE" => nil
    })

    Gatehouse.Config.put_scoped(:estate_host_copy, Path.join(dir, "etc/platform.exs"))
    %{estate: estate, pointer: pointer, shop: shop}
  end

  describe "deployment/FR-460/S1" do
    @describetag scenario: "deployment/FR-460/S1"

    test "facts of one repository", %{tmp_dir: dir} do
      %{estate: estate, pointer: pointer, shop: shop} = pointed(dir)

      out = capture_io(fn -> Mix.Tasks.Lagrange.Platform.run(["show", "shop", "--json"]) end)
      facts = JSON.decode!(out)

      assert facts["source"] == "pointer"
      assert facts["pointer"] == pointer
      assert facts["estate"] == estate
      assert facts["mirror_url"] == "op@host.test:/srv/git/shop.git"
      assert facts["consumers"] == []
      assert facts["pins"] == %{"kit" => "manual"}
      assert facts["forward"] == %{"never" => "a person pushes"}
      assert facts["branch"] == "main"
      assert facts["dir"] == shop
      assert facts["seats"] == []
    end

    test "the text form names the same facts", %{tmp_dir: dir} do
      pointed(dir)

      out = capture_io(fn -> Mix.Tasks.Lagrange.Platform.run(["show", "kit"]) end)

      assert out =~ "mirror_url: op@host.test:/srv/git/kit.git"
      assert out =~ "consumers: shop"
      assert out =~ "forward: to public"
      assert out =~ "source: pointer"
    end

    test "an unknown flag is refused", %{tmp_dir: dir} do
      pointed(dir)

      assert_raise Mix.Error, ~r/unknown flag --jsn/, fn ->
        Mix.Tasks.Lagrange.Platform.run(["show", "shop", "--jsn"])
      end
    end
  end

  describe "deployment/FR-460/S2" do
    @describetag scenario: "deployment/FR-460/S2"

    test "an undeclared repository", %{tmp_dir: dir} do
      pointed(dir)

      error =
        assert_raise Mix.Error, fn -> Mix.Tasks.Lagrange.Platform.run(["show", "nope"]) end

      assert error.message =~ "nope"
      assert error.message =~ "kit, shop"
    end
  end
end
