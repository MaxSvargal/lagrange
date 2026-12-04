defmodule Gatehouse.EstateTest do
  # protects: deployment/FR-491, the estate is one literal file read without running it;
  # deployment/FR-492, every command finds the same estate and its own repository
  use ExUnit.Case, async: true

  alias Gatehouse.Estate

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

  describe "deployment/FR-491/S1" do
    @describetag scenario: "deployment/FR-491/S1"

    test "an estate reads into connection facts", %{tmp_dir: dir} do
      assert {:ok, estate} = Estate.read(write(dir, "estate.exs", @estate))

      shop = estate.repos["shop"]
      assert shop.mirror_url == "op@host.test:/srv/git/shop.git"
      assert shop.branch == "main"
      assert shop.forward == {:never, "a person pushes"}
      assert shop.pins == %{"kit" => :manual}
      assert estate.repos["kit"].consumers == ["shop"]
      assert estate.repos["kit"].forward == {:to, :public}
    end
  end

  describe "deployment/FR-491/S2" do
    @describetag scenario: "deployment/FR-491/S2"

    test "a wrong key is refused by its path", %{tmp_dir: dir} do
      cases = [
        {"hots", ~s(:product,\n      host:), ~s(:product,\n      hots:), "repos.shop.hots"},
        {"nowhere", ~s(:product,\n      host: "dev"), ~s(:product,\n      host: "nowhere"),
         "repos.shop.host"},
        {"never", ~s(never: "a person pushes"), ~s(never: ""), "repos.shop.forward"},
        {"public", "forward: [never:",
         ~s(public: "https://u:pw@git.test/shop.git", forward: [never:), "repos.shop.public"}
      ]

      for {name, from, to, path} <- cases do
        text = String.replace(@estate, from, to)
        assert text != @estate, name
        file = write(dir, name <> ".exs", text)

        assert {:error, message} = Estate.read(file), name
        assert message =~ file, name
        assert message =~ path, name
        refute message =~ "pw@", name
      end
    end

    test "a password in a host address is refused too", %{tmp_dir: dir} do
      text = String.replace(@estate, ~s("host.test"), ~s("ssh://u:secret@host.test"))
      assert {:error, message} = Estate.read(write(dir, "address.exs", text))
      assert message =~ "hosts.dev.address"
      refute message =~ "secret"
    end
  end

  describe "deployment/FR-491/S3" do
    @describetag scenario: "deployment/FR-491/S3"

    test "no code runs while reading", %{tmp_dir: dir} do
      marker = Path.join(dir, "MARKER")
      text = String.replace(@estate, "version: 1", "version: File.touch!(#{inspect(marker)})")
      file = write(dir, "code.exs", text)

      assert {:error, message} = Estate.read(file)
      assert message =~ "#{file}:2:"
      refute File.exists?(marker)
    end
  end

  defp isolate(dir, env) do
    home = Path.join(dir, "home")
    File.mkdir_p!(home)

    Gatehouse.Config.put_scoped(
      :env,
      Map.merge(%{"HOME" => home, "XDG_CONFIG_HOME" => nil, "LAGRANGE_ESTATE" => nil}, env)
    )

    Gatehouse.Config.put_scoped(:estate_host_copy, Path.join(dir, "etc/platform.exs"))
    home
  end

  defp pointer(home, keys), do: write(home, ".config/lagrange/estate.exs", inspect(keys))

  defp checkout(dir, remote) do
    File.mkdir_p!(dir)
    {_, 0} = System.cmd("git", ["init", "-q", dir])
    {_, 0} = System.cmd("git", ["-C", dir, "remote", "add", "server", remote])
    dir
  end

  describe "deployment/FR-492/S1" do
    @describetag scenario: "deployment/FR-492/S1"

    test "a pointer finds the estate and the checkout", %{tmp_dir: dir} do
      home = isolate(dir, %{})
      estate = write(dir, "estates/estate.exs", @estate)
      shop = checkout(Path.join(dir, "shop-elixir"), "op@host.test:/srv/git/shop.git")
      pointer(home, estate: estate, dirs: %{"shop" => shop})

      assert {:ok, located} = Estate.locate(shop)
      assert located.source == :pointer
      assert located.file == estate
      assert located.pointer == Path.join(home, ".config/lagrange/estate.exs")
      assert located.repo == "shop"
      assert located.rule == :remote_url
      assert located.dir == shop
    end
  end

  describe "deployment/FR-492/S2" do
    @describetag scenario: "deployment/FR-492/S2"

    test "the order of the sources", %{tmp_dir: dir} do
      estates =
        for name <- ~w(a b c), into: %{} do
          text = String.replace(@estate, "host.test", "#{name}.test")
          {name, write(dir, "estates/#{name}.exs", text)}
        end

      host_copy = write(dir, "etc/platform.exs", File.read!(estates["a"]))
      home = isolate(dir, %{"LAGRANGE_ESTATE" => estates["c"]})
      pointer(home, estate: estates["b"])
      cwd = checkout(Path.join(dir, "elsewhere"), "op@other.test:/srv/git/other.git")

      assert {:ok, %{source: :env, file: file}} = Estate.locate(cwd)
      assert file == estates["c"]

      isolate(dir, %{})
      assert {:ok, %{source: :host_copy, file: ^host_copy, estate: estate}} = Estate.locate(cwd)
      assert estate.hosts["dev"].address == "a.test"

      File.rm!(host_copy)
      assert {:ok, %{source: :pointer, file: file}} = Estate.locate(cwd)
      assert file == estates["b"]
    end
  end
end
