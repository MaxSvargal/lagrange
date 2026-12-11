# protects: a push that moves main of a mirror row marked `canary: true` writes the new sha to lagrange-canary-request and returns, a push to another ref writes nothing, the account's lagrange-canary.path starts lagrange-canary.service, and a second converge changes nothing (deployment/FR-418/S1, S3, S4); lagrange-canary builds the newest sha once with `mix lagrange.canary --landed SHA --host`, a landing during a run costs one more run at the newest sha, and the run ends with one `canary` verdict row naming the failed PRODUCT:STEP, `warned` and never `red`, with no Axonn on any host row (deployment/FR-418/S2, deployment/FR-419/S1 to S3, S5)
defmodule LagrangeHost.LoopHostCanaryTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2, group: 0, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @helper Path.join(@role, "files/lagrange-canary")
  @verdict Path.join(@role, "files/lagrange-verdict")
  @repos [%{"name" => "demo", "branch" => "develop", "canary" => true}]

  # The heavy-run door: records where and with what it ran, prints the canned product lines, and
  # on its first run moves the request on as a landing during the run would.
  @heavy ~S"""
  #!/bin/sh
  echo "$(git rev-parse HEAD) $*" >> "$STUB_RECORD"
  cat "$STUB_OUT"
  n=$(($(wc -l < "$STUB_RECORD")))
  if [ "$n" = 1 ] && [ -f "$STUB_ADVANCE" ]; then
    for sha in $(cat "$STUB_ADVANCE"); do
      printf '%s\n' "$sha" > "$STUB_REQUEST.tmp" && mv "$STUB_REQUEST.tmp" "$STUB_REQUEST"
    done
  fi
  exit 0
  """

  defp commit(work, text) do
    File.write!(Path.join(work, "marker"), text)
    git(~w(add marker), cd: work)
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
    {mirror, shas}
  end

  defp request(mirror), do: Path.join(mirror, "lagrange-canary-request")

  defp ask(mirror, sha), do: File.write!(request(mirror), sha <> "\n")

  defp run_helper(dir, mirror, output, advance \\ []) do
    File.write!(Path.join(dir, "out"), output)
    File.write!(Path.join(dir, "record"), "")
    File.write!(Path.join(dir, "advance"), Enum.join(advance, "\n"))
    if advance == [], do: File.rm!(Path.join(dir, "advance"))
    heavy = Path.join(dir, "heavy")
    File.write!(heavy, @heavy)
    File.chmod!(heavy, 0o755)

    System.cmd("bash", [@helper, mirror],
      stderr_to_stdout: true,
      env: [
        {"HOME", Path.join(dir, "home")},
        {"LAGRANGE_VERDICTS", Path.join(dir, "stream.jsonl")},
        {"LAGRANGE_VERDICT", @verdict},
        {"LAGRANGE_CANARY_HEAVY", heavy},
        {"LAGRANGE_CANARY_DIR", Path.join(dir, "canary")},
        {"LAGRANGE_CANARY_LOGS", Path.join(dir, "logs")},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_RECORD", Path.join(dir, "record")},
        {"STUB_OUT", Path.join(dir, "out")},
        {"STUB_ADVANCE", Path.join(dir, "advance")},
        {"STUB_REQUEST", request(mirror)}
      ]
    )
  end

  defp rows(dir) do
    case File.read(Path.join(dir, "stream.jsonl")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      _ -> []
    end
  end

  defp ended(dir),
    do: Enum.filter(rows(dir), &(&1["gate"] == "canary" and &1["row"] == "verdict"))

  defp record(dir),
    do: dir |> Path.join("record") |> File.read!() |> String.split("\n", trim: true)

  describe "deployment/FR-419 the verdict row" do
    @describetag scenario: "deployment/FR-419/S1"

    test "a failing product is named in a warned row", %{tmp_dir: dir} do
      {mirror, [sha]} = landed(dir, 1)
      ask(mirror, sha)

      out =
        "canary: fail reelsberry precommit: x (lagrange abc)\ncanary-failed: reelsberry:precommit\n"

      assert {_, 0} = run_helper(dir, mirror, out)

      assert [row] = ended(dir)
      assert row["status"] == "warned"
      assert row["commit"] == sha
      assert row["failed"] == ["reelsberry:precommit"]
      assert row["repo"] == "demo"
      refute File.exists?(request(mirror))
    end

    @tag scenario: "deployment/FR-419/S2"
    test "healthy products give an ok row with no failed list", %{tmp_dir: dir} do
      {mirror, [sha]} = landed(dir, 1)
      ask(mirror, sha)

      assert {_, 0} =
               run_helper(
                 dir,
                 mirror,
                 "canary: ok reelsberry test (lagrange abc)\ncanary-failed: \n"
               )

      assert [row] = ended(dir)
      assert row["status"] == "ok"
      assert row["failed"] in [nil, []]
    end

    @tag scenario: "deployment/FR-419/S3"
    test "a blocking product is not rebuilt on the host", %{tmp_dir: dir} do
      {mirror, [sha]} = landed(dir, 1)
      ask(mirror, sha)

      out =
        "canary: fail reelsberry precommit: x (lagrange abc)\ncanary-failed: reelsberry:precommit\n"

      assert {_, 0} = run_helper(dir, mirror, out)

      assert [call] = record(dir)
      assert call =~ "mix lagrange.canary --landed #{sha} --host"
      assert call =~ sha
      assert Enum.all?(rows(dir), &(&1["status"] != "red"))
      refute Enum.any?(ended(dir), &("example" in List.wrap(&1["failed"])))
    end

    @tag scenario: "deployment/FR-419/S5"
    test "a product that cannot be fetched is named", %{tmp_dir: dir} do
      {mirror, [sha]} = landed(dir, 1)
      ask(mirror, sha)

      out = "canary: skipped reelsberry fetch (lagrange abc)\ncanary-failed: \n"
      assert {_, 0} = run_helper(dir, mirror, out)

      assert [row] = ended(dir)
      assert row["status"] == "warned"
      assert row["failed"] == ["reelsberry:fetch"]
    end

    test "a run that began and did not end is a started row the boot pass marks lost", %{
      tmp_dir: dir
    } do
      {mirror, [sha]} = landed(dir, 1)
      ask(mirror, sha)
      assert {_, 0} = run_helper(dir, mirror, "canary-failed: \n")

      assert Enum.any?(
               rows(dir),
               &(&1["gate"] == "canary" and &1["row"] == "started")
             )
    end
  end

  describe "deployment/FR-418 the run" do
    @describetag scenario: "deployment/FR-418/S2"

    test "two landings during a run build only the newest", %{tmp_dir: dir} do
      {mirror, [a, b, c]} = landed(dir, 3)
      ask(mirror, a)

      assert {_, 0} = run_helper(dir, mirror, "canary-failed: \n", [b, c])

      built = for line <- record(dir), do: line |> String.split(" ") |> hd()
      assert built == [a, c]
      refute File.exists?(request(mirror))
      assert Enum.map(ended(dir), & &1["commit"]) == [a, c]
    end

    @tag scenario: "deployment/FR-418/S1"
    test "no request starts nothing", %{tmp_dir: dir} do
      {mirror, _} = landed(dir, 1)

      assert {_, 0} = run_helper(dir, mirror, "canary-failed: \n")
      assert record(dir) == []
      assert rows(dir) == []
    end
  end

  describe "deployment/FR-419/S4 no Axonn on the host" do
    @describetag scenario: "deployment/FR-419/S4"

    test "axonn is on no host row" do
      hits =
        for path <- Path.wildcard(Path.join(@role, "**/*")),
            File.regular?(path),
            Path.basename(path) in ~w(main.yml lagrange-canary canary.yml lagrange-canary.path.j2 lagrange-canary.service.j2 post-receive.j2),
            File.read!(path) =~ ~r/axonn/i,
            do: Path.relative_to(path, @role)

      assert hits == []
    end
  end

  # The mirror's hook and the account's units, over the real tasks.
  describe "deployment/FR-418 the hook and the units" do
    @describetag :local_play

    defp converge(dir, repos, files \\ ["mirrors.yml"]) do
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
          "lagrange_loop_repos" => repos,
          "lagrange_loop_canary" => Path.join(dir, "bin/lagrange-canary"),
          "lagrange_loop_prepush_owner" => user(),
          "lagrange_loop_as" => Path.join(dir, "bin/lagrange-as"),
          "lagrange_acct" => %{"name" => "dev1"},
          "lagrange_acct_home" => home,
          "lagrange_acct_uid" => elem(Integer.parse(elem(System.cmd("id", ["-u"]), 0)), 0),
          "lagrange_acct_gid" => elem(Integer.parse(elem(System.cmd("id", ["-g"]), 0)), 0),
          "lagrange_acct_logs" => Path.join(home, "loops/logs"),
          "lagrange_acct_prepush_rows" => repos
        },
        files,
        [{"STUB_LOG", Path.join(dir, "log")}]
      )
    end

    defp push(dir, refspecs) do
      mirror = Path.join(dir, "srv/git/demo.git")
      work = Path.join(dir, "work")

      if not File.dir?(work) do
        git(~w(init --initial-branch=develop #{work}))
        git(~w(commit --allow-empty -m first), cd: work)
      end

      git(["push", mirror | refspecs], cd: work)
      git(~w(rev-parse HEAD), cd: work)
    end

    @tag scenario: "deployment/FR-418/S1"
    test "a push that moves main writes the request", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @repos)
      mirror = Path.join(dir, "srv/git/demo.git")

      sha = push(dir, ~w(develop:main))

      assert File.read!(request(mirror)) == sha <> "\n", out
      assert Path.wildcard(Path.join(mirror, "lagrange-canary-request.*")) == []
    end

    @tag scenario: "deployment/FR-418/S3"
    test "another ref starts nothing", %{tmp_dir: dir} do
      {_, 0} = converge(dir, @repos)
      mirror = Path.join(dir, "srv/git/demo.git")

      push(dir, ~w(develop:lane/x develop:refs/tags/v1))

      refute File.exists?(request(mirror))
    end

    @tag scenario: "deployment/FR-418/S4"
    test "a second converge changes nothing and a forward row keeps forwarding", %{tmp_dir: dir} do
      target = Path.join(dir, "github/demo.git")
      git(~w(init --bare --initial-branch=main #{target}))
      key = Path.join(dir, "keys/lagrange_forward")
      File.mkdir_p!(Path.dirname(key))
      File.write!(key, "not a key\n")
      row = hd(@repos) |> Map.put("forward", target) |> Map.put("forward_key", key)

      {_, 0} = converge(dir, [row])
      {out, 0} = converge(dir, [row])
      assert out =~ "changed=0", out

      mirror = Path.join(dir, "srv/git/demo.git")
      sha = push(dir, ~w(develop:main))
      assert File.read!(request(mirror)) == sha <> "\n"

      assert Enum.any?(1..100, fn _ ->
               File.exists?(Path.join(mirror, "forward.log")) ||
                 receive do
                   :never -> false
                 after
                   100 -> false
                 end
             end)
    end

    @tag scenario: "deployment/FR-418/S1"
    test "the account's path unit watches the request and starts the one-shot service",
         %{tmp_dir: dir} do
      {out, 0} = converge(dir, @repos, ["canary.yml"])
      units = Path.join(dir, "homes/dev1/.config/systemd/user")
      mirror = Path.join(dir, "srv/git/demo.git")

      path = File.read!(Path.join(units, "lagrange-canary.path"))
      assert path =~ "PathChanged=#{request(mirror)}", out
      service = File.read!(Path.join(units, "lagrange-canary.service"))
      assert service =~ "Type=oneshot"
      assert service =~ ~r/ExecStart=-.*lagrange-canary.* .*demo\.git/
      assert File.read!(Path.join(dir, "log")) =~ "enable --now lagrange-canary.path"
      assert File.exists?(Path.join(dir, "bin/lagrange-canary"))

      {out, 0} = converge(dir, @repos, ["canary.yml"])
      assert out =~ "changed=0", out
    end
  end
end
