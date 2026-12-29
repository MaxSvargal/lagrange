defmodule Lagrange.Loop.HostParityTest do
  # protects: two hosts leave the same records: one recorded scenario,
  # replayed by a stub agent CLI under a `local` profile and under a
  # `staging` profile whose service unit runs `watch`, is started by one
  # read of the base, reviewed, archived, landed and deployed to staging,
  # and gives the same run events, commits, staging tag, inbox items,
  # status and prompt bytes once the closed list of host fields is
  # normalised; a host that behaves differently fails naming the first
  # record and field, and a widened normaliser fails.
  use Lagrange.Loop.Case, async: false

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.{HostDeployStub, HostProfile, Parity, ServiceManagerStub, Watch}
  alias Lagrange.Loop.Stand.ReplayCli

  @skill ".claude/skills/openspec-apply-change/SKILL.md"
  @req "x/FR-#{200 + 2}"
  # Both hosts deploy at one time, so the tag's day is the same on each.
  @staged_at ~U[2099-01-01 00:00:00Z]
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  # The recorded scenario: one approved change of two tasks, then the
  # reviewer's pass; with `red_first` the first turn's tree fails the
  # check and a later turn repairs it.
  defp scenario(red_first) do
    first =
      if red_first,
        do: [
          ReplayCli.turn("s1", "one, not yet", write: %{"lib/a.ex" => "RED"}),
          ReplayCli.turn("s1", "one", write: %{"lib/a.ex" => "a"})
        ],
        else: [ReplayCli.turn("s1", "one", write: %{"lib/a.ex" => "a"})]

    first ++
      [
        ReplayCli.turn("s1", "two", write: %{"lib/b.ex" => "b"}, tokens: 2000),
        ReplayCli.verdict("r1", "pass")
      ]
  end

  # A host: its own directory holding the checkout, the profile's root and
  # the profile file inside that root.
  defp host!(dir, name, service) do
    home = Path.join(dir, name)

    checkout =
      repo!(
        home,
        %{
          "c" =>
            planned("status: approved\nland: whole\n", %{
              tasks: tasks(["1.1 One", "1.2 Two"]),
              spec: @spec_text
            })
        },
        config: "[staging: [host: :staging]]",
        files: %{@skill => "---\nname: openspec-apply-change\n---\nApply.\n"}
      )

    root = Path.join(home, "_loop")
    profile = Path.join(root, "loop_host.exs")
    File.mkdir_p!(root)
    # The run's own database: with none named, each read of the profile probes localhost
    # for 2 s and `setup` starts the loop's own Postgres in Docker.
    settings = [
      name: name,
      service: service,
      root: root,
      database: Application.fetch_env!(:lagrange_loop, Lagrange.Loop.Repo)[:url]
    ]

    File.write!(profile, inspect(settings))

    %{
      home: home,
      checkout: checkout,
      root: root,
      profile: profile,
      replay: Path.join(home, "replay")
    }
  end

  # Two reads of the base, as a running `watch` makes them: the first
  # starts the approved change and the loop runs to its landing in this
  # process; the second finds nothing to start, leaves the digest
  # and deploys the landed base, which the host's check has made green.
  defp watch!(checkout, executable) do
    test = self()
    deploy = HostDeployStub.install!(Path.join(Path.dirname(checkout), "deploy"))

    start = fn kind, changes, opts ->
      result =
        Watch.run(
          checkout,
          kind,
          changes,
          opts ++
            [
              agent: Lagrange.Loop.Agent.Cli,
              check: fn dir, _gate, _base, _opts -> check(dir) end,
              fingerprint: fn _env -> "stub gate" end,
              prepare: false,
              preflight: false
            ]
        )

      send(test, {:ran, result})
    end

    opts = [
      base: "main",
      profile: HostProfile.load!(checkout),
      agent_opts: [executable: executable],
      staging: [cmd: deploy.cmd, now: @staged_at]
    ]

    decision = Watch.tick(checkout, opts ++ [start: start])
    assert [%{changes: ["c"], kind: "code"}] = decision.loops
    assert_received {:ran, {:ok, :converged, loop}}
    head = git!(checkout, ["rev-parse", "main"])
    git!(checkout, ["update-ref", "refs/remotes/origin/green", head])

    assert %{loops: [], staging: {:deployed, %{commit: ^head}}} =
             Watch.tick(checkout, opts ++ [start: start])

    assert HostDeployStub.calls(deploy) == ["deps.get", "host.deploy --host staging --json"]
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
    loop = watch!(host.checkout, executable)
    {records(host, loop), host}
  end

  # The staging-like host: `setup` writes the systemd unit, and the stub
  # service manager starts it with the unit's directory and environment.
  # The unit's command is `mix lagrange.loop watch`; the started unit makes
  # the reads of the base `watch` makes.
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

    LagrangeTestKit.Shell.capture()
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
        watch!(unit.working_directory, executable)
      end)

    {records(host, loop), host}
  end

  @tag scenario: ["coding-loop/FR-142/S1", "testing/FR-12276/S2"]
  test "the local and the staging-like host leave the same records", %{dir: dir} do
    {local, local_host} = local_run(dir, scenario(false))
    {staging, staging_host} = staging_run(dir, scenario(false))

    assert :ok == Parity.compare({local, local_host}, {staging, staging_host})

    assert [{:prompt, [bytes: first]}, {:prompt, _}, {:prompt, [bytes: review]}] =
             Enum.filter(staging, &match?({:prompt, _}, &1))

    assert String.starts_with?(review, "Review the finished change c in ")

    assert String.starts_with?(first, "/openspec-apply-change c 1.1\n")
    assert first =~ "git -C #{staging_host.root}/worktrees/product/"
    # The landing: the base's first parent is the merge of the change, and
    # the branch's two task commits and archive ride under it.
    subjects = for {:commit, c} <- local, do: c[:subject]
    assert subjects == ["fixture", "C 1.1", "C 1.2", "c: archive", "c"]
    assert Enum.any?(local, &match?({:event, [{:kind, "landed"} | _]}, &1))
    merge = List.last(for {:commit, c} <- local, do: c[:sha])
    assert [tag] = for({:staging_tag, t} <- local, do: t)
    assert tag[:name] == "staging-2099-01-01-1" and tag[:commit] == merge
    assert tag[:message] =~ "digest: #{HostDeployStub.digest()}"
    assert tag[:message] =~ "landed: c"
    assert [digest] = for({:inbox, item} <- local, item[:kind] == "digest", do: item)
    assert digest[:kind] == "digest" and digest[:addressee] == "orchestrator"
  end

  @tag scenario: "coding-loop/FR-142/S2"
  test "a host whose loop runs with another repairs fails naming the run event and its kind",
       %{dir: dir} do
    {local, local_host} = local_run(dir, scenario(true))

    # The planted host-local setting: the staging checkout's working copy
    # sets `repairs: 0`; the base both hosts run on is unchanged.
    plant = fn host ->
      file = Path.join(host.checkout, ".gatehouse.exs")
      File.write!(file, String.replace(File.read!(file), "loop: [", "loop: [repairs: 0, "))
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
    host = %{root: dir, checkout: dir}

    assert {:error, message} =
             Parity.compare({[], host}, {[], host}, Parity.host_fields() ++ [:trailers])

    assert message =~ "`trailers`, outside the closed list"
  end
end
