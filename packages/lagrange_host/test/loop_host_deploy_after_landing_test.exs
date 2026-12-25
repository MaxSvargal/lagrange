# protects: a push that moves main of a mirror row marked `prepush: true` whose tree's .gatehouse.exs names `deploy:` writes lagrange-deploy-request and returns before any deploy, and the account's lagrange-deploy.path starts lagrange-deploy.service; lagrange-deploy runs `mix host.deploy --host ALIAS` once at the newest requested sha whose tree a green prepush row names, and ends each request in one `deployed`, `failed` or `skipped` verdict row and one notice (deployment/FR-1496/S1, S2); `mix gatehouse.land.deploy_host` prints the alias of `land: [deploy: [host: ALIAS]]`
defmodule LagrangeHost.LoopHostDeployAfterLandingTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2, group: 0, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @helper Path.join(@role, "files/lagrange-deploy")
  @verdict Path.join(@role, "files/lagrange-verdict")
  @repos [%{"name" => "demo", "branch" => "develop", "prepush" => true}]
  @config ~s|[land: [deploy: [host: "prod"]]]\n|

  # `mix` as the helper calls it: `host.deploy` records the checked-out sha and its argv, exits
  # $STUB_DEPLOY_EXIT and on its first run moves the request on as a landing during the run would.
  @mix ~S"""
  #!/bin/sh
  case "$1" in
    deps.get) exit 0 ;;
    gatehouse.land.deploy_host)
      host=$(sed -n 's/.*host: "\([^"]*\)".*/\1/p' .gatehouse.exs)
      [ -z "$host" ] || echo "deploy-host: $host"
      exit 0 ;;
    host.deploy)
      echo "$(git rev-parse HEAD) $*" >> "$STUB_RECORD"
      echo "deploy: step one"
      echo "deploy: cutover failed"
      if [ "$(wc -l < "$STUB_RECORD")" -eq 1 ] && [ -f "$STUB_ADVANCE" ]; then
        cp "$STUB_ADVANCE" "$STUB_REQUEST.tmp" && mv "$STUB_REQUEST.tmp" "$STUB_REQUEST"
      fi
      exit "${STUB_DEPLOY_EXIT:-0}" ;;
  esac
  exit 0
  """

  @notice ~S"""
  #!/bin/sh
  printf '%s\n' "$1" >> "$STUB_NOTICES"
  """

  defp stubs(dir) do
    LagrangeHost.LoopHostCase.write_bins(dir, %{"mix" => @mix, "notice" => @notice})
    File.write!(Path.join(dir, "record"), "")
  end

  defp stub_env(dir, mirror) do
    [
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
      {"HOME", Path.join(dir, "home")},
      {"LAGRANGE_VERDICTS", Path.join(dir, "stream.jsonl")},
      {"LAGRANGE_VERDICT", @verdict},
      {"LAGRANGE_DEPLOY_DIR", Path.join(dir, "deploy")},
      {"LAGRANGE_DEPLOY_LOGS", Path.join(dir, "logs")},
      {"LAGRANGE_DEPLOY_NOTICE", Path.join(dir, "bin/notice")},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_RECORD", Path.join(dir, "record")},
      {"STUB_ADVANCE", Path.join(dir, "advance")},
      {"STUB_NOTICES", Path.join(dir, "notices")},
      {"STUB_REQUEST", request(mirror)}
    ]
  end

  defp commit(work, text, config \\ @config) do
    File.write!(Path.join(work, ".gatehouse.exs"), config)
    File.write!(Path.join(work, "marker"), text)
    git(~w(add .gatehouse.exs marker), cd: work)
    git(["commit", "-m", text], cd: work)
    git(~w(rev-parse HEAD), cd: work)
  end

  # A mirror whose main holds `n` commits, and the shas, oldest first.
  defp landed(dir, n) do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    git(~w(init --bare --initial-branch=main #{mirror}))
    git(~w(init --initial-branch=main #{work}))
    shas = for i <- 1..n, do: commit(work, "c#{i}")
    git(~w(push #{mirror} main), cd: work)
    {mirror, work, shas}
  end

  defp request(mirror), do: Path.join(mirror, "lagrange-deploy-request")

  defp ask(mirror, sha), do: File.write!(request(mirror), sha <> "\n")

  defp prepush_row(dir, sha, code) do
    {_, 0} =
      System.cmd("bash", [@verdict, "end", "prepush", sha, "run-#{code}", "#{code}", "repo=demo"],
        env: [{"LAGRANGE_VERDICTS", Path.join(dir, "stream.jsonl")}]
      )
  end

  defp run_helper(dir, mirror, extra \\ []) do
    System.cmd("bash", [@helper, mirror],
      stderr_to_stdout: true,
      env: stub_env(dir, mirror) ++ extra
    )
  end

  defp ended(dir) do
    case File.read(Path.join(dir, "stream.jsonl")) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.map(&JSON.decode!/1)
        |> Enum.filter(&(&1["gate"] == "deploy" and &1["row"] == "verdict"))

      _ ->
        []
    end
  end

  defp record(dir),
    do: dir |> Path.join("record") |> File.read!() |> String.split("\n", trim: true)

  defp notices(dir) do
    case File.read(Path.join(dir, "notices")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      _ -> []
    end
  end

  describe "deployment/FR-1496/S1 a green main is deployed" do
    @describetag scenario: "deployment/FR-1496/S1"

    test "the deploy runs once with the host at the sha and ends in one deployed row", %{
      tmp_dir: dir
    } do
      stubs(dir)
      {mirror, _work, [sha]} = landed(dir, 1)
      prepush_row(dir, sha, 0)
      ask(mirror, sha)

      assert {_, 0} = run_helper(dir, mirror)

      assert record(dir) == ["#{sha} host.deploy --host prod"]
      assert [row] = ended(dir)
      assert row["status"] == "deployed"
      assert row["commit"] == sha
      assert row["repo"] == "demo"
      assert row["note"] =~ ~r/deployed to prod in \d+s/
      assert [notice] = notices(dir)
      assert notice =~ "deployed to prod"
      refute File.exists?(request(mirror))
    end

    test "a main whose commit differs from the proved one deploys on the proved tree", %{
      tmp_dir: dir
    } do
      stubs(dir)
      {mirror, work, [proved]} = landed(dir, 1)
      tree = git(~w(rev-parse #{proved}^{tree}), cd: work)

      merge =
        git(~w(commit-tree #{tree} -p #{proved} -m merge), cd: work)

      git(~w(push #{mirror} #{merge}:refs/heads/main), cd: work)
      prepush_row(dir, proved, 0)
      ask(mirror, merge)

      assert {_, 0} = run_helper(dir, mirror)

      assert record(dir) == ["#{merge} host.deploy --host prod"]
      assert [%{"status" => "deployed", "commit" => ^merge}] = ended(dir)
    end

    test "a landing during a deploy costs one more deploy at the newest sha", %{tmp_dir: dir} do
      stubs(dir)
      {mirror, _work, [a, b, c]} = landed(dir, 3)
      for sha <- [a, b, c], do: prepush_row(dir, sha, 0)
      File.write!(Path.join(dir, "advance"), c <> "\n")
      ask(mirror, a)

      assert {_, 0} = run_helper(dir, mirror)

      assert Enum.map(record(dir), &hd(String.split(&1, " "))) == [a, c]
      assert Enum.map(ended(dir), & &1["commit"]) == [a, c]
      assert length(notices(dir)) == 2
      refute File.exists?(request(mirror))
    end

    test "a failed deploy names its step and the log's last lines", %{tmp_dir: dir} do
      stubs(dir)
      {mirror, _work, [sha]} = landed(dir, 1)
      prepush_row(dir, sha, 0)
      ask(mirror, sha)

      assert {_, 0} = run_helper(dir, mirror, [{"STUB_DEPLOY_EXIT", "1"}])

      assert [row] = ended(dir)
      assert row["status"] == "failed"
      assert row["failed"] == ["deploy"]
      assert row["note"] =~ "deploy: cutover failed"
      assert [notice] = notices(dir)
      assert notice =~ "failed at deploy"
    end
  end

  describe "deployment/FR-1496/S2 a head with no green prepush is not deployed" do
    @describetag scenario: "deployment/FR-1496/S2"

    test "no deploy runs and one skipped row names the missing prepush", %{tmp_dir: dir} do
      stubs(dir)
      {mirror, _work, [proved, sha]} = landed(dir, 2)
      prepush_row(dir, proved, 0)
      prepush_row(dir, sha, 1)
      ask(mirror, sha)

      assert {_, 0} = run_helper(dir, mirror)

      assert record(dir) == []
      assert [row] = ended(dir)
      assert row["status"] == "skipped"
      assert row["commit"] == sha
      assert row["failed"] == ["prepush"]
      assert row["note"] =~ "no recorded green prepush"
      assert [notice] = notices(dir)
      assert notice =~ "skipped"
      refute File.exists?(request(mirror))
    end
  end

  describe "deployment/FR-1496/S3 a landing on a staging product ships with no checks" do
    @describetag scenario: "deployment/FR-1496/S3"

    @staging ~s|[land: [deploy: [staging: "ship.sh"]]]\n|

    defp staged(dir, script) do
      stubs(dir)
      {mirror, work, _} = landed(dir, 1)
      File.write!(Path.join(work, "ship.sh"), script)
      git(~w(add ship.sh), cd: work)
      sha = commit(work, "staged", @staging)
      git(~w(push #{mirror} main), cd: work)
      ask(mirror, sha)
      {mirror, sha}
    end

    test "the script runs once at the sha without a prepush row", %{tmp_dir: dir} do
      {mirror, sha} = staged(dir, ~S|echo "$(git rev-parse HEAD) ship" >> "$STUB_RECORD"|)

      assert {_, 0} = run_helper(dir, mirror, [{"LAGRANGE_SERVE", "/bin/sh"}])

      assert record(dir) == ["#{sha} ship"]
      assert [%{"status" => "deployed", "commit" => ^sha, "note" => note}] = ended(dir)
      assert note =~ "deployed to staging"
      refute File.exists?(request(mirror))
    end

    test "a failing script ends in a failed row", %{tmp_dir: dir} do
      {mirror, _sha} = staged(dir, "echo broken build; exit 3")

      assert {_, 0} = run_helper(dir, mirror, [{"LAGRANGE_SERVE", "/bin/sh"}])

      assert [%{"status" => "failed", "failed" => ["deploy"], "note" => note}] = ended(dir)
      assert note =~ "broken build"
    end

    test "a host that serves no staging runs nothing", %{tmp_dir: dir} do
      {mirror, _sha} = staged(dir, ~S(echo ship >> "$STUB_RECORD"))

      assert {_, 0} = run_helper(dir, mirror, [{"LAGRANGE_SERVE", Path.join(dir, "none")}])

      assert record(dir) == []
      assert [%{"status" => "skipped", "failed" => ["serve"]}] = ended(dir)
    end
  end

  describe "mix gatehouse.land.deploy_host" do
    defp deploy_host(dir, config) do
      File.write!(Path.join(dir, ".gatehouse.exs"), config)

      Gatehouse.Config.with_scoped(:root, dir, fn ->
        capture_io(fn -> Mix.Tasks.Gatehouse.Land.DeployHost.run([]) end)
      end)
    end

    test "prints the alias, nothing when unset, and refuses another value", %{tmp_dir: dir} do
      assert deploy_host(dir, @config) == "deploy-host: prod\n"
      assert deploy_host(dir, "[land: [proof: :local]]\n") == ""
      assert deploy_host(dir, "[land: [deploy: [staging: \"ship.sh\"]]]\n") == ""

      assert_raise Mix.Error, ~r/land: \[deploy: \[host: :prod\]\]/, fn ->
        deploy_host(dir, "[land: [deploy: [host: :prod]]]\n")
      end
    end
  end

  # The mirror's hook and the account's units, over the real tasks.
  describe "deployment/FR-1496/S1 the hook and the units" do
    @describetag :local_play
    @describetag scenario: "deployment/FR-1496/S1"

    defp converge(dir, files, extra \\ %{}) do
      LagrangeHost.LoopHostCase.write_bins(dir, %{
        "lagrange-as" =>
          "#!/bin/sh\nwhile [ \"${1#-}\" != \"$1\" ]; do f=$1; shift; [ \"$f\" = -s ] && exec \"$@\"; done\nshift\nexec \"$@\"\n",
        "systemctl" => "#!/bin/sh\necho \"systemctl $*\" >> \"$STUB_LOG\"\nexit 0\n"
      })

      home = Path.join(dir, "homes/dev1")
      File.mkdir_p!(home)

      LagrangeHost.LoopHostCase.play(
        dir,
        %{
          "lagrange_loop_group" => group(),
          "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
          "lagrange_loop_mirror_owner" => user(),
          "lagrange_loop_key_owner" => user(),
          "lagrange_loop_mirror_root_group" => group(),
          "lagrange_loop_repos" => @repos,
          "lagrange_loop_deploy" => Path.join(dir, "bin/lagrange-deploy"),
          "lagrange_loop_prepush_owner" => user(),
          "lagrange_loop_as" => Path.join(dir, "bin/lagrange-as"),
          "lagrange_acct" => %{"name" => "dev1"},
          "lagrange_acct_home" => home,
          "lagrange_acct_uid" => elem(Integer.parse(elem(System.cmd("id", ["-u"]), 0)), 0),
          "lagrange_acct_gid" => elem(Integer.parse(elem(System.cmd("id", ["-g"]), 0)), 0),
          "lagrange_acct_logs" => Path.join(home, "loops/logs"),
          "lagrange_acct_prepush_rows" => @repos
        }
        |> Map.merge(extra),
        files,
        [{"STUB_LOG", Path.join(dir, "log")}]
      )
    end

    defp push(dir, config) do
      mirror = Path.join(dir, "srv/git/demo.git")
      work = Path.join(dir, "work")

      if not File.dir?(work), do: git(~w(init --initial-branch=develop #{work}))

      sha = commit(work, "c#{System.unique_integer([:positive])}", config)

      {out, 0} =
        System.cmd("git", ["push", mirror, "develop:main"],
          cd: work,
          stderr_to_stdout: true,
          env: stub_env(dir, mirror)
        )

      {sha, out}
    end

    test "a green landing writes the request and returns before any deploy", %{tmp_dir: dir} do
      stubs(dir)
      {out, 0} = converge(dir, ["mirrors.yml", "deploy.yml"])
      mirror = Path.join(dir, "srv/git/demo.git")

      {sha, push_out} = push(dir, @config)

      assert File.read!(request(mirror)) == sha <> "\n", out <> push_out
      assert Path.wildcard(Path.join(mirror, "lagrange-deploy-request.*")) == []
      assert record(dir) == []
      assert ended(dir) == []
    end

    test "a landing whose .gatehouse.exs names no deploy writes no request", %{tmp_dir: dir} do
      stubs(dir)
      {_, 0} = converge(dir, ["mirrors.yml"])
      mirror = Path.join(dir, "srv/git/demo.git")

      push(dir, "[land: [proof: :local]]\n")

      refute File.exists?(request(mirror))
    end

    test "the account's path unit watches the request and starts the one-shot service", %{
      tmp_dir: dir
    } do
      {out, 0} = converge(dir, ["deploy.yml"])
      units = Path.join(dir, "homes/dev1/.config/systemd/user")
      mirror = Path.join(dir, "srv/git/demo.git")

      assert File.read!(Path.join(units, "lagrange-deploy.path")) =~
               "PathChanged=#{request(mirror)}",
             out

      service = File.read!(Path.join(units, "lagrange-deploy.service"))
      assert service =~ "Type=oneshot"
      assert service =~ ~r/ExecStart=-.*lagrange-deploy.* .*demo\.git/
      refute service =~ "LAGRANGE_DEPLOY_NOTICE"
      assert File.read!(Path.join(dir, "log")) =~ "enable --now lagrange-deploy.path"
      assert File.exists?(Path.join(dir, "bin/lagrange-deploy"))

      {out, 0} = converge(dir, ["deploy.yml"])
      assert out =~ "changed=0", out
    end

    test "a host that deploys nothing stops a running path unit and keeps it off after a reboot",
         %{
           tmp_dir: dir
         } do
      {_out, 0} = converge(dir, ["deploy.yml"])
      off = %{"lagrange_loop_deploy_after_landing" => false}
      {out, 0} = converge(dir, ["deploy.yml"], off)

      wants = "homes/dev1/.config/systemd/user/paths.target.wants/lagrange-deploy.path"
      assert {:error, :enoent} = File.lstat(Path.join(dir, wants)), out
      assert File.read!(Path.join(dir, "log")) =~ "disable --now lagrange-deploy.path"

      {out, 0} = converge(dir, ["deploy.yml"], off)
      assert out =~ "changed=0", out
    end
  end
end
