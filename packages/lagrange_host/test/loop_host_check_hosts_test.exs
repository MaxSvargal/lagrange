# protects: deployment/FR-455/S1, a client host names its check hosts: one key made once, each named mirror's
# pushes forwarded to the check host's mirror with it beside the row's own forward, and the host seats file
# protects: the rendered hook forwards main unheld to a fleet check host and holds it for a loop host or the own URL of a row the fleet does not place (deployment/FR-1529/S1 to S3)
defmodule LagrangeHost.LoopHostCheckHostsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-455/S1"

  import LagrangeHost.LoopHostCase

  @host "gate@178.172.172.255"

  defp converge(dir, repos) do
    play(
      dir,
      %{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_key_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_repos" => repos,
        "lagrange_loop_check_hosts" => [%{"host" => @host, "repos" => ["lagrange", "resher"]}],
        "lagrange_loop_check_host_key" => Path.join(dir, "etc/check-host.key"),
        "lagrange_loop_heavy_seats" => Path.join(dir, "etc/heavy-seats.exs")
      },
      ~w(mirrors.yml check_hosts.yml),
      []
    )
  end

  defp fleet_hook(
         dir,
         hosts,
         rows \\ [%{"name" => "lagrange", "branch" => "main"}],
         repo \\ "lagrange"
       ) do
    path = Path.join(dir, "fleet.exs")
    File.write!(path, inspect(%{hosts: hosts}, limit: :infinity))
    {:ok, fleet} = LagrangeHost.Fleet.read(path)
    {:ok, derived} = LagrangeHost.Fleet.derive(fleet, "dev")

    vars = %{
      "lagrange_loop_group" => group(),
      "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
      "lagrange_loop_mirror_owner" => user(),
      "lagrange_loop_key_owner" => user(),
      "lagrange_loop_mirror_root_group" => group(),
      "lagrange_loop_repos" => LagrangeHost.Fleet.forward_rows(derived, rows),
      "lagrange_loop_check_hosts" => []
    }

    assert {out, 0} = play(dir, vars, ~w(mirrors.yml), [])
    hook = Path.join(dir, "srv/git/#{repo}.git/hooks/post-receive")
    assert File.exists?(hook), out

    for line <- String.split(File.read!(hook), "\n"),
        String.starts_with?(line, "forward "),
        do: line
  end

  defp row(name, ssh, role),
    do: %{name: name, ssh: ssh, role: role, products: ["lagrange"], fleet_key: "ssh-ed25519 K"}

  @tag scenario: "deployment/FR-1529/S1"
  test "a fleet forward to a check host forwards main unheld", %{tmp_dir: dir} do
    hosts = [row("dev", "dev1@130.17.17.61", :loop), row("check", @host, :check)]

    assert ["forward #{@host}:/srv/git/lagrange.git /etc/lagrange/fleet.key 0 dev"] ==
             fleet_hook(dir, hosts)
  end

  @tag scenario: "deployment/FR-1529/S2"
  test "a fleet forward to a loop host keeps the hold", %{tmp_dir: dir} do
    hosts = [row("dev", "dev1@130.17.17.61", :loop), row("loop2", "loop@10.0.0.3", :loop)]

    assert ["forward loop@10.0.0.3:/srv/git/lagrange.git /etc/lagrange/fleet.key 1 dev"] ==
             fleet_hook(dir, hosts)
  end

  @tag scenario: "deployment/FR-1529/S3"
  test "the own forward URL of a row the fleet does not place keeps the hold beside a check-host fleet",
       %{tmp_dir: dir} do
    hosts = [row("dev", "dev1@130.17.17.61", :loop), row("check", @host, :check)]
    key = Path.join(dir, "keys/shop_forward")
    url = Path.join(dir, "github/shop.git")
    own = %{"name" => "shop", "branch" => "main", "forward" => url, "forward_key" => key}

    assert ["forward #{url} #{key} 1 ''"] == fleet_hook(dir, hosts, [own], "shop")
  end

  defp heads(repo), do: git(["for-each-ref", "--format=%(refname)", "refs/heads"], cd: repo)

  defp eventually(fun, tries \\ 200) do
    cond do
      fun.() -> :ok
      tries == 0 -> flunk("the forward did not arrive")
      true -> Process.sleep(100) && eventually(fun, tries - 1)
    end
  end

  test "one check host for two repositories", %{tmp_dir: dir} do
    target = Path.join(dir, "github/lagrange.git")
    git(~w(init --bare --initial-branch=main #{target}))
    own_key = Path.join(dir, "keys/lagrange_forward")
    File.mkdir_p!(Path.dirname(own_key))
    File.write!(own_key, "not a key\n")

    repos = [
      %{"name" => "lagrange", "branch" => "main", "forward" => target, "forward_key" => own_key},
      %{"name" => "resher", "branch" => "main"}
    ]

    assert {out, 0} = converge(dir, repos)
    key = Path.join(dir, "etc/check-host.key")
    pub = File.read!(key <> ".pub")
    assert pub =~ "ssh-ed25519 ", out
    assert out =~ String.trim(pub), out
    assert Bitwise.band(File.stat!(key).mode, 0o777) == 0o640

    assert {out, 0} = converge(dir, repos)
    assert out =~ ~r/changed=0/, out
    assert File.read!(key <> ".pub") == pub

    {seats, _} = Code.eval_file(Path.join(dir, "etc/heavy-seats.exs"))

    for repo <- ~w(lagrange resher) do
      assert [{name, opts}] = Keyword.fetch!(seats, String.to_atom(repo))
      assert to_string(name) == @host
      assert opts[:host] == @host
      assert opts[:remote] == "#{@host}:/srv/git/#{repo}.git"
    end

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    calls = Path.join(dir, "ssh.calls")
    File.write!(Path.join(bin, "ssh"), "#!/bin/sh\necho \"$*\" >> '#{calls}'\nexit 1\n")
    File.chmod!(Path.join(bin, "ssh"), 0o755)

    work = Path.join(dir, "work")
    git(~w(init --initial-branch=main #{work}))
    File.write!(Path.join(work, "a"), "a\n")
    git(~w(add a), cd: work)
    git(~w(commit -q -m a), cd: work)

    for repo <- ~w(lagrange resher) do
      {_, 0} =
        System.cmd("git", ["push", "-q", Path.join(dir, "srv/git/#{repo}.git"), "main"],
          cd: work,
          stderr_to_stdout: true,
          env: [
            {"PATH", bin <> ":" <> System.get_env("PATH")},
            {"GIT_CONFIG_GLOBAL", "/dev/null"}
          ]
        )
    end

    eventually(fn -> heads(target) =~ "refs/heads/main" end)

    eventually(fn ->
      File.exists?(calls) and
        Enum.all?(~w(lagrange resher), &(File.read!(calls) =~ "/srv/git/#{&1}.git"))
    end)

    for line <- String.split(File.read!(calls), "\n", trim: true) do
      assert line =~ "-i #{key} -o IdentitiesOnly=yes -o BatchMode=yes", line
      assert line =~ @host, line
    end
  end
end
