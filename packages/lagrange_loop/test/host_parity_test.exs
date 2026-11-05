defmodule Lagrange.Loop.HostParityTest do
  # protects: two hosts leave the same records: one recorded scenario,
  # replayed by a stub agent CLI under a `local` profile and under a
  # `staging` profile whose loop the service unit starts, gives the same
  # run events, commits, status and prompt bytes once the closed list of
  # host fields is normalised; a host that behaves differently fails
  # naming the first record and field, and a widened normaliser fails.
  use Lagrange.Loop.Case, async: false

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.{HostProfile, Parity, ReplayCli, Runner, ServiceManagerStub}

  @skill ".claude/skills/openspec-apply-change/SKILL.md"

  # The recorded scenario: one change of two tasks; with `red_first` the
  # first turn's tree fails the check and a later turn repairs it.
  defp scenario(red_first) do
    first =
      if red_first,
        do: [
          ReplayCli.turn("s1", "one, not yet", write: %{"lib/a.ex" => "RED"}),
          ReplayCli.turn("s1", "one", write: %{"lib/a.ex" => "a"})
        ],
        else: [ReplayCli.turn("s1", "one", write: %{"lib/a.ex" => "a"})]

    first ++ [ReplayCli.turn("s1", "two", write: %{"lib/b.ex" => "b"}, tokens: 2000)]
  end

  # A host: its own directory holding the checkout, the profile's root and
  # the profile file inside that root.
  defp host!(dir, name, service) do
    home = Path.join(dir, name)

    checkout =
      repo!(home, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}},
        files: %{@skill => "---\nname: openspec-apply-change\n---\nApply.\n"}
      )

    root = Path.join(home, "_loop")
    profile = Path.join(root, "loop_host.exs")
    File.mkdir_p!(root)
    File.write!(profile, "[name: #{inspect(name)}, service: :#{service}, root: #{inspect(root)}]")

    %{
      home: home,
      checkout: checkout,
      root: root,
      profile: profile,
      replay: Path.join(home, "replay")
    }
  end

  defp loop!(checkout, executable) do
    {:ok, :converged, loop} =
      Runner.run(checkout, ["c"],
        agent: Lagrange.Loop.Agent.Cli,
        agent_opts: [executable: executable],
        check: fn dir, _gate, _base -> check(dir) end,
        prepare: false,
        preflight: false
      )

    loop
  end

  defp records(host, loop) do
    profile = HostProfile.load!(host.checkout)
    Parity.records(host.checkout, loop, profile, ReplayCli.prompts(host.replay))
  end

  # The local host: a person runs the loop in the checkout.
  defp local_run(dir, turns) do
    host = host!(dir, "local", :none)
    executable = ReplayCli.install!(host.replay, turns)
    with_env(%{"LAGRANGE_LOOP_HOST" => host.profile})
    loop = loop!(host.checkout, executable)
    {records(host, loop), host}
  end

  # The staging-like host: `setup` writes the systemd unit, and the stub
  # service manager starts it with the unit's directory and environment.
  # The unit's command is `mix lagrange.loop watch`; until `watch` reaches
  # this branch the started unit runs the loop the way `watch` starts it.
  defp staging_run(dir, turns, plant \\ fn _host -> :ok end) do
    host = host!(dir, "staging", :systemd)
    plant.(host)
    executable = ReplayCli.install!(host.replay, turns)
    manager = ServiceManagerStub.install!(host.home)
    user_home = Path.join(host.home, "home")
    File.mkdir_p!(user_home)

    with_env(%{
      "LAGRANGE_LOOP_HOST" => host.profile,
      "HOME" => user_home,
      "PATH" => manager.bin <> ":" <> System.get_env("PATH")
    })

    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    File.cd!(host.checkout, fn -> Mix.Tasks.Lagrange.Loop.run(["setup"]) end)
    assert ServiceManagerStub.calls(manager) == []

    unit =
      ServiceManagerStub.unit(
        Path.join([user_home, ".config", "systemd", "user", "lagrange-loop-product.service"])
      )

    assert tl(unit.exec) == ["lagrange.loop", "watch"]

    loop =
      ServiceManagerStub.start(unit, fn unit ->
        assert unit.env["LAGRANGE_LOOP_HOST"] == host.profile
        loop!(unit.working_directory, executable)
      end)

    {records(host, loop), host}
  end

  @tag scenario: "coding-loop/FR-142/S1"
  test "the local and the staging-like host leave the same records", %{dir: dir} do
    {local, local_host} = local_run(dir, scenario(false))
    {staging, staging_host} = staging_run(dir, scenario(false))

    assert :ok == Parity.compare({local, local_host}, {staging, staging_host})

    assert [{:prompt, [bytes: first]}, {:prompt, _}] =
             Enum.filter(staging, &match?({:prompt, _}, &1))

    assert String.starts_with?(first, "/openspec-apply-change c 1.1\n")
    assert first =~ "git -C #{staging_host.root}/worktrees/product/"
    assert Enum.count(local, &match?({:commit, _}, &1)) == 3
  end

  @tag scenario: "coding-loop/FR-142/S2"
  test "a host whose loop runs with another repairs fails naming the run event and its kind",
       %{dir: dir} do
    {local, local_host} = local_run(dir, scenario(true))

    # The planted host-local setting: the staging checkout's working copy
    # sets `repairs: 0`; the base both hosts run on is unchanged.
    plant = fn host ->
      file = Path.join(host.checkout, ".gatehouse.exs")
      File.write!(file, String.replace(File.read!(file), "loop: []", "loop: [repairs: 0]"))
    end

    {staging, staging_host} = staging_run(dir, scenario(true), plant)

    assert {:error, message} = Parity.compare({local, local_host}, {staging, staging_host})
    assert message =~ "run event `repair`"
    assert message =~ "field `kind`"
    assert message =~ ~s("restart")
  end

  @tag scenario: "coding-loop/FR-142/S3"
  test "a comparator whose host field list also holds trailers fails naming trailers", %{
    dir: dir
  } do
    {local, local_host} = local_run(dir, scenario(false))
    {staging, staging_host} = staging_run(dir, scenario(false))

    assert {:error, message} =
             Parity.compare(
               {local, local_host},
               {staging, staging_host},
               Parity.host_fields() ++ [:trailers]
             )

    assert message =~ "`trailers`, outside the closed list"
  end
end
