defmodule LagrangeHost.MoleculeImageTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1090, the apt layer is baked into a second image, and one smoke scenario per role runs on the bare one

  alias LagrangeHost.Molecule
  alias LagrangeHost.Molecule.Image

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    roles = Path.join(root, "roles")
    role(roles, "base", ["acl", "socat"])
    role(roles, "names", ["nftables"])

    image = Path.join(root, "image")
    File.mkdir_p!(image)

    File.cp!(
      Path.join(Image.dir(), "Dockerfile.molecule"),
      Path.join(image, "Dockerfile.molecule")
    )

    Image.write([roles], image)

    state = Path.join(root, "state")
    File.mkdir_p!(state)
    File.write!(Path.join(state, "rehearse_ed25519"), "")
    File.write!(Path.join(state, "rehearse_ed25519.pub"), "ssh-ed25519 AAAA test\n")

    File.write!(
      Path.join(root, "ops/host.exs") |> tap(&File.mkdir_p!(Path.dirname(&1))),
      inspect(%{release: "demo"})
    )

    File.mkdir_p!(Path.join(root, "ops/ansible"))

    File.write!(
      Path.join(root, "ops/ansible/tools.pin"),
      "ANSIBLE_CORE=2.18.6\nMOLECULE=25.6.0\n"
    )

    scenario(root, "names_smoke", "smoke: true\n")
    scenario(root, "names_more", "")

    {:ok, roles: roles, image: image, state: state, root: root}
  end

  defp role(roles, name, packages) do
    dir = Path.join([roles, name, "defaults"])
    File.mkdir_p!(dir)
    list = Enum.map_join(packages, &"  - #{&1}\n")

    File.write!(
      Path.join(dir, "main.yml"),
      "lagrange_#{name}_other: 1\nlagrange_#{name}_packages:\n#{list}"
    )
  end

  defp scenario(root, name, marker) do
    dir = Path.join([root, "ops/ansible/molecule", name])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "molecule.yml"), marker <> "driver:\n  name: default\n")
  end

  # A fake `docker` that knows the tags it built, and records every call.
  defp docker(present \\ []) do
    {:ok, agent} = Agent.start_link(fn -> %{tags: MapSet.new(present), calls: []} end)

    runner = fn exe, args, _opts ->
      Agent.get_and_update(agent, fn state ->
        state = %{state | calls: state.calls ++ [[exe | args]]}

        case [exe | args] do
          ["docker", "image", "inspect", tag] ->
            {if(tag in state.tags, do: {"[]", 0}, else: {"no such image", 1}), state}

          ["docker", "build" | rest] ->
            tag = rest |> Enum.drop_while(&(&1 != "-t")) |> Enum.at(1)
            {{"", 0}, %{state | tags: MapSet.put(state.tags, tag)}}

          _ ->
            {{"", 0}, state}
        end
      end)
    end

    {runner, fn -> Agent.get(agent, & &1.calls) end}
  end

  defp run(context, name, runner) do
    config = LagrangeHost.load(context.root)

    Molecule.run(config, context.root, name,
      runner: runner,
      state: context.state,
      port: 2222,
      image_dir: context.image
    )
  end

  defp builds(calls), do: for(["docker", "build" | args] <- calls, do: args)

  defp started(calls),
    do: for(["docker", "run", "-d" | args] <- calls, do: List.last(args))

  defp tag(context, stage), do: Image.tag(context.image, "ssh-ed25519 AAAA test", stage)

  describe "testing/FR-1090/S1" do
    @describetag scenario: "testing/FR-1090/S1"

    test "a built digest builds nothing", context do
      {runner, calls} = docker([tag(context, :pkgs)])

      assert run(context, "names_more", runner) == :ok
      assert builds(calls.()) == []
      assert started(calls.()) == [tag(context, :pkgs)]
    end
  end

  describe "testing/FR-1090/S2" do
    @describetag scenario: "testing/FR-1090/S2"

    test "a changed package list builds a new tag once", context do
      old = tag(context, :pkgs)
      role(context.roles, "names", ["nftables", "chrony"])
      Image.write([context.roles], context.image)
      {runner, calls} = docker([old])

      assert run(context, "names_more", runner) == :ok
      assert [build] = builds(calls.())
      new = build |> Enum.drop_while(&(&1 != "-t")) |> Enum.at(1)
      assert new != old
      assert new == tag(context, :pkgs)
      assert ["--target", "pkgs"] == build |> Enum.drop_while(&(&1 != "--target")) |> Enum.take(2)

      assert run(context, "names_more", runner) == :ok
      assert length(builds(calls.())) == 1
    end

    test "the digest covers the Dockerfile, the list and the key", context do
      pkgs = tag(context, :pkgs)
      assert pkgs =~ ~r/^lagrange-molecule-host:pkgs-[0-9a-f]{12}$/
      assert Image.tag(context.image, "ssh-ed25519 BBBB other", :pkgs) != pkgs

      File.write!(Path.join(context.image, "Dockerfile.molecule"), "FROM x AS bare\n", [:append])
      assert tag(context, :pkgs) != pkgs
    end

    test "the list is the roles' union, sorted, each once", context do
      role(context.roles, "more", ["socat", "chrony"])

      assert Image.packages([context.roles]) == ["acl", "chrony", "nftables", "socat"]
      assert Image.text(["socat", "acl"]) =~ ~r/\A# .*\nacl\nsocat\n\z/
    end

    test "a templated entry is refused naming the role", context do
      role(context.roles, "names", ["{{ lagrange_x }}"])

      assert_raise ArgumentError, ~r/names\/defaults\/main.yml: lagrange_names_packages/, fn ->
        Image.packages([context.roles])
      end
    end
  end

  describe "testing/FR-1090/S3" do
    @describetag scenario: "testing/FR-1090/S3"

    test "the Dockerfile list drifts from the roles", context do
      assert Image.drift([context.roles], context.image) == :ok

      role(context.roles, "names", ["nftables", "chrony"])
      assert {:error, text} = Image.drift([context.roles], context.image)
      assert text =~ "missing chrony"
      assert text =~ Path.join(context.image, "Dockerfile.molecule")
    end

    test "a list entry no role declares fails too", context do
      role(context.roles, "names", [])
      assert {:error, text} = Image.drift([context.roles], context.image)
      assert text =~ "not declared nftables"
    end
  end

  describe "testing/FR-1090/S4" do
    @describetag scenario: "testing/FR-1090/S4"

    test "a smoke scenario uses the bare image and the other the baked one", context do
      {runner, calls} = docker()

      assert run(context, "names_smoke", runner) == :ok
      assert run(context, "names_more", runner) == :ok

      assert started(calls.()) == [tag(context, :bare), tag(context, :pkgs)]
      assert [bare, pkgs] = builds(calls.())
      assert "bare" in bare
      assert "pkgs" in pkgs
    end
  end
end
