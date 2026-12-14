# protects: `mix host.fleet primary` hands the old primary's refs to the new one before the fleet changes, swaps their roles, converges the old primary first, and leaves the fleet unchanged when a ref cannot move (deployment/FR-2044/S1 to S3), and keeps every role when the new primary already holds :loop (deployment/FR-2201/S4)
# protects: a checkout's claims and ids remote is the git primary's mirror whatever its origin, and an armed forward target refuses refs/claims and refs/ids naming the primary (deployment/FR-2303/S1, S2)
defmodule LagrangeHost.HostFleetPrimaryTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import LagrangeHost.LoopHostCase, only: [seed_mirror: 1, git: 1, git: 2]
  import LagrangeHost.LoopHostCheckoutsCase, only: [converge: 3, seed_clone: 2, clone: 2]

  alias LagrangeHost.Fleet

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @hosts [
    %{name: "dev", ssh: "dev1@10.0.0.1", role: :loop, products: ["lagrange", "shop"], dir: "dev"},
    %{name: "check", ssh: "gate@10.0.0.2", role: :check, products: ["lagrange"], dir: "check"},
    %{name: "loop2", ssh: "loop@10.0.0.3", role: :loop, products: ["lagrange"], dir: "loop2"},
    %{name: "other", ssh: "o@10.0.0.4", role: :loop, products: ["blog"], dir: "other"}
  ]

  defp fleet!(dir) do
    path = Path.join(dir, "fleet.exs")
    File.write!(path, inspect(%{hosts: @hosts}, limit: :infinity))
    path
  end

  defp deps(test, refusal \\ nil) do
    [
      transfer: fn old, new, product ->
        send(test, {:step, {:transfer, old.name, new.name, product}})
        refusal || :ok
      end,
      converge: fn dir ->
        send(test, {:step, {:converge, Path.basename(dir)}})
        :ok
      end
    ]
  end

  defp switch(argv, deps) do
    capture_io(fn ->
      result =
        try do
          Mix.Tasks.Host.Fleet.run(argv, deps)
        rescue
          e in Mix.Error -> {:error, e.message}
        end

      send(self(), {:result, result})
    end)

    receive(do: ({:result, result} -> result))
  end

  defp steps(acc \\ []) do
    receive do
      {:step, step} -> steps([step | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "deployment/FR-2044/S1"
  test "the new primary takes the old one's refs, then the fleet flips, then the old converges first",
       %{tmp_dir: dir} do
    path = fleet!(dir)

    assert :ok = switch(["primary", "check", "--fleet", path], deps(self()))

    assert steps() == [
             {:transfer, "dev", "check", "lagrange"},
             {:converge, "dev"},
             {:converge, "check"},
             {:converge, "loop2"}
           ]

    {:ok, fleet} = Fleet.read(path)
    assert fleet.primary == "check"
    assert Fleet.primary(fleet).name == "check"
    assert Fleet.host(fleet, "check").role == :loop
    assert Fleet.host(fleet, "dev").role == :check
    assert Fleet.host(fleet, "other").role == :loop
  end

  @tag scenario: "deployment/FR-2044/S2"
  test "a ref the new primary cannot fast-forward stops the switch with the fleet unchanged",
       %{tmp_dir: dir} do
    path = fleet!(dir)
    before = File.read!(path)
    refusal = {:error, "!\trefs/heads/main:refs/heads/main\t[rejected] (non-fast-forward)"}

    assert {:error, message} =
             switch(["primary", "check", "--fleet", path], deps(self(), refusal))

    assert message =~ "refs/heads/main" and message =~ "unchanged", message
    assert steps() == [{:transfer, "dev", "check", "lagrange"}]
    assert File.read!(path) == before
  end

  @tag scenario: "deployment/FR-2044/S3"
  test "the primary already, or a host the fleet lacks, is refused before anything runs",
       %{tmp_dir: dir} do
    path = fleet!(dir)

    assert {:error, message} = switch(["primary", "dev", "--fleet", path], deps(self()))
    assert message =~ "primary already"

    assert {:error, message} = switch(["primary", "gone", "--fleet", path], deps(self()))
    assert message =~ ~s("gone")

    assert steps() == []
  end

  @tag scenario: "deployment/FR-2201/S4"
  test "a row of both roles becomes the primary with every row's role kept", %{tmp_dir: dir} do
    path = Path.join(dir, "fleet.exs")
    hosts = List.update_at(@hosts, 1, &%{&1 | role: [:loop, :check]})
    File.write!(path, inspect(%{hosts: hosts}, limit: :infinity))

    assert :ok = switch(["primary", "check", "--fleet", path], deps(self()))

    {:ok, fleet} = Fleet.read(path)
    assert Fleet.primary(fleet).name == "check"
    assert Enum.map(fleet.hosts, & &1.role) == Enum.map(hosts, & &1.role)
  end

  @claim_hosts [
    %{
      name: "a",
      ssh: "git@10.0.0.1",
      role: :loop,
      products: ["demo"],
      host_key: "ssh-ed25519 HOSTA",
      fleet_key: "ssh-ed25519 KEYA"
    },
    %{
      name: "ci",
      ssh: "ci@10.0.0.2",
      role: :check,
      products: ["demo"],
      host_key: "ssh-ed25519 HOSTCI",
      fleet_key: "ssh-ed25519 KEYCI"
    }
  ]
  @git_shell ~s(restrict,command="git-shell -c \\"$SSH_ORIGINAL_COMMAND\\"")
  @primary_url "git@10.0.0.1:/srv/git/demo.git"

  defp claim_fleet(dir) do
    path = Path.join(dir, "fleet.exs")
    File.write!(path, inspect(%{primary: "a", hosts: @claim_hosts}, limit: :infinity))
    {:ok, fleet} = Fleet.read(path)
    fleet
  end

  defp bare_git(dir, args) do
    System.cmd("git", ["-c", "core.hooksPath=/dev/null" | args],
      cd: dir,
      stderr_to_stdout: true,
      env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}]
    )
  end

  @tag :local_play
  @tag scenario: "deployment/FR-2303/S1"
  test "the claims and ids remote of a CI host checkout is the mirror of the primary and a claim lands there",
       %{tmp_dir: dir} do
    {:ok, derived} = Fleet.derive(claim_fleet(dir), "ci")
    assert derived.claim_remotes == %{"demo" => @primary_url}
    assert {:ok, %{claim_remotes: claims} = primary} = Fleet.derive(claim_fleet(dir), "a")
    assert claims == %{}

    # the ssh leg (deployment/FR-478): the primary's mirror owner admits the CI host's fleet key
    # under git-shell, and the CI host offers that key to the primary and knows its host key
    assert primary.authorized == [@git_shell <> " ssh-ed25519 KEYCI"]
    assert derived.peers == ["10.0.0.1"]
    assert derived.known_hosts == ["10.0.0.1 ssh-ed25519 HOSTA"]

    mirror = seed_mirror(dir)
    seed_clone(dir, mirror)
    fleet_vars = %{"lagrange_fleet" => Map.new(derived, fn {k, v} -> {to_string(k), v} end)}
    accounts = %{"name" => "dev1", "lanes" => 1, "slots" => 1, "plan" => "max_5x"}

    {out, 0} = converge(dir, accounts, vars: fleet_vars)
    checkout = clone(dir, "dev1")
    assert git(~w(remote get-url origin), cd: checkout) == mirror, out
    assert git(~w(remote get-url server), cd: checkout) == @primary_url, out

    {out, 0} = converge(dir, accounts, vars: fleet_vars)
    assert git(~w(remote get-url server), cd: checkout) == @primary_url, out
    assert out =~ ~r/server remote points at the git primary's mirror[^\n]*\n\s*ok: /, out

    primary = Path.join(dir, "primary/demo.git")
    git(~w(init -q --bare #{primary}))
    git(["config", "url.#{primary}.insteadOf", @primary_url], cd: checkout)
    blob = git(~w(hash-object -w mix.lock), cd: checkout)
    git(~w(push -q server #{blob}:refs/claims/a-change), cd: checkout)

    assert {_, 0} = bare_git(primary, ~w(rev-parse -q --verify refs/claims/a-change))
    assert {_, 1} = bare_git(mirror, ~w(rev-parse -q --verify refs/claims/a-change))
  end

  @tag scenario: "deployment/FR-2303/S2"
  test "an armed forward target refuses a claim or an id ref, naming the primary's url",
       %{tmp_dir: dir} do
    hook =
      Path.join(
        LagrangeHost.priv(),
        "ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive"
      )

    target = Path.join(dir, "target.git")
    {_, 0} = bare_git(dir, ~w(init -q --bare -b main #{target}))
    {_, 0} = bare_git(target, ~w(config receive.advertisePushOptions true))
    File.cp!(hook, Path.join(target, "hooks/pre-receive"))
    File.chmod!(Path.join(target, "hooks/pre-receive"), 0o755)
    File.write!(Path.join(target, "lagrange-forward-target"), "primary=#{@primary_url}\nfrom=a\n")
    File.write!(Path.join(target, "lagrange-forward-armed"), "a\n")

    work = Path.join(dir, "work")
    {_, 0} = bare_git(dir, ~w(init -q -b main #{work}))
    File.write!(Path.join(work, "x"), "x\n")
    {blob, 0} = bare_git(work, ~w(hash-object -w x))
    blob = String.trim(blob)

    for ref <- ~w(refs/claims/x refs/ids/deployment/FR-1) do
      assert {out, status} = bare_git(work, ["push", target, "#{blob}:#{ref}"])
      assert status != 0, out
      assert out =~ @primary_url, out
      assert {_, 1} = bare_git(target, ["rev-parse", "-q", "--verify", ref])
    end
  end
end
