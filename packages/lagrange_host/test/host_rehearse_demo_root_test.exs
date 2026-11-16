defmodule LagrangeHost.HostRehearseDemoRootTest do
  @moduledoc "`deployment/FR-226`: `mix host.rehearse` finds a package scenario's product root."
  # protects: a package scenario rehearses from the Lagrange checkout, on the package's demo root

  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    state = Path.join(tmp, "state")
    File.mkdir_p!(state)
    File.write!(Path.join(state, "rehearse_ed25519"), "key\n")
    File.write!(Path.join(state, "rehearse_ed25519.pub"), "ssh-ed25519 AAAA test\n")
    checkout = Path.join(tmp, "checkout")
    File.mkdir_p!(checkout)
    {:ok, state: state, checkout: checkout}
  end

  # Records each call. A collections install into the package's own tree is refused, so a
  # stub never writes a stamp there; with `refuse_molecule: true` the `molecule test` call
  # is refused too; every other call succeeds.
  defp runner(test, opts \\ []) do
    fn exe, args, run_opts ->
      send(test, {:ran, exe, args, run_opts})

      cond do
        exe == "uvx" and "ansible-galaxy" in args -> {"stub refuses the install", 1}
        opts[:refuse_molecule] && exe == "uvx" && "molecule" in args -> {"stub refuses", 1}
        true -> {"", 0}
      end
    end
  end

  defp rehearse(name, deps) do
    {result, _output} =
      with_io(fn -> catch_raise(fn -> Mix.Tasks.Host.Rehearse.run([name], deps) end) end)

    result
  end

  defp catch_raise(fun) do
    fun.()
  rescue
    e in Mix.Error -> {:raised, Exception.message(e)}
  end

  defp calls do
    receive do
      {:ran, exe, args, opts} -> [{exe, args, opts} | calls()]
    after
      0 -> []
    end
  end

  @tag subject: "deployment/FR-226/S1"
  test "deployment/FR-226/S1 a package scenario runs from a checkout without ops/host.exs",
       %{state: state, checkout: checkout} do
    fixture = fn name, _opts -> flunk("rehearsed #{name} as a fixture") end
    runner = runner(self(), refuse_molecule: true)
    deps = [root: checkout, runner: runner, state: state, port: 2222, fixture: fixture]

    # A real install on this machine may have left a current stamp in the package's own
    # `.collections`; then the install is skipped and the first `uvx` call is `molecule test`.
    assert {:raised, message} = rehearse("cohost", deps)
    assert message =~ "collections failed" or message =~ "molecule test -s cohost failed"

    calls = calls()

    assert Enum.any?(calls, fn {exe, args, _} ->
             exe == "docker" and "run" in args and
               Enum.any?(args, &String.starts_with?(&1, "lagrange-molecule-cohost-"))
           end)

    {_, uvx, uvx_opts} = Enum.find(calls, fn {exe, _, _} -> exe == "uvx" end)

    assert uvx_opts[:cd] == Path.join(LagrangeHost.priv(), "ansible")

    assert ("ansible-core==" <> LagrangeHost.ansible_core(demo(), LagrangeHost.demo_root())) in uvx
  end

  @tag subject: "deployment/FR-226/S1"
  test "deployment/FR-226/S1 the demo root is a product root the package ships" do
    root = LagrangeHost.demo_root()
    assert File.regular?(Path.join(root, "ops/host.exs"))
    assert %{release: "demo", kind: :product} = demo()

    for file <- ~w(tools.pin requirements.yml) do
      assert File.read!(Path.join(root, "ops/ansible/#{file}")) ==
               File.read!(Path.join(LagrangeHost.priv(), "ansible/#{file}"))
    end
  end

  @tag subject: "deployment/FR-226/S2"
  test "deployment/FR-226/S2 a name that is no scenario is rehearsed as a fixture",
       %{state: state, checkout: checkout} do
    test = self()

    fixture = fn name, _opts ->
      send(test, {:fixture, name})
      LagrangeHost.Report.item("ok", "release", "#{name} is current")
    end

    deps = [root: checkout, runner: runner(test), state: state, port: 2222, fixture: fixture]

    assert :ok = rehearse("demo", deps)
    assert_received {:fixture, "demo"}
    assert calls() == []
  end

  @tag subject: "deployment/FR-226/S3"
  test "deployment/FR-226/S3 a product root keeps its own scenario and root",
       %{state: state, checkout: root} do
    File.mkdir_p!(Path.join(root, "ops/ansible/molecule/cohost"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "shop"}))

    File.write!(
      Path.join(root, "ops/ansible/tools.pin"),
      "ANSIBLE_CORE=2.18.6\nMOLECULE=25.6.0\n"
    )

    fixture = fn name, _opts -> flunk("rehearsed #{name} as a fixture") end
    deps = [root: root, runner: runner(self()), state: state, port: 2222, fixture: fixture]

    assert :ok = rehearse("cohost", deps)

    {_, _args, opts} =
      Enum.find(calls(), fn {exe, args, _} -> exe == "uvx" and "molecule" in args end)

    assert opts[:cd] == Path.join(root, "ops/ansible")
    env = Map.new(opts[:env])
    assert env["LAGRANGE_REPO_ROOT"] == root
    assert env["LAGRANGE_PRODUCT"] == "shop"
  end

  defp demo, do: LagrangeHost.load(LagrangeHost.demo_root())
end
