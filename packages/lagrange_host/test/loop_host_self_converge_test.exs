# protects: a push by the loop owner that moves the self-converging mirror's main asks root's lagrange-self-converge for it, which runs the play the last operator converge left with the roles of the landed commit, once, at the newest request, and only when a role or services.env differs; a commit main lacks, one that does not descend from the converged commit and a failed play end in one red `converge` row and exit 1, and the next landing starts from the same commit (deployment/FR-12260/S1 to S6); an operator's converge leaves that play, its values and the units, and an empty name removes the path unit (deployment/FR-12261/S1, S2); the tags are the host's setting (deployment/FR-12260/S7, FR-12261/S3), the paths compared are those of the landed converge.paths (FR-12260/S8), and a gate script is replaced by a rename, so a run in progress ends on the text it started with (deployment/FR-12270)
defmodule LagrangeHost.LoopHostSelfConvergeTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2, group: 0, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @helper Path.join(@role, "files/lagrange-self-converge")
  @verdict Path.join(@role, "files/lagrange-verdict")
  @role_dir "packages/lagrange_host/priv/ansible/roles/loop_host"
  @role_file @role_dir <> "/files/wrapper"
  @paths "packages/lagrange_host/priv/ansible/converge.paths"

  # The play: records its argv and the role file it would install, and moves the request on when told to.
  @uvx ~S"""
  #!/bin/sh
  echo "$(cat "${ANSIBLE_ROLES_PATH#*/kit/ansible/roles:}/loop_host/files/wrapper") $PWD $*" >> "$STUB_RECORD"
  if [ -f "$STUB_ADVANCE" ]; then mv "$STUB_ADVANCE" "$STUB_REQUEST"; fi
  echo 'fatal: [demo]: FAILED! => {"msg": "no space"}'
  exit "${STUB_EXIT:-0}"
  """

  defp commit(work, files) do
    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(work, path)))
      File.write!(Path.join(work, path), text)
    end

    git(~w(add -A), cd: work)
    git(["commit", "-m", "c", "--allow-empty"], cd: work)
    git(~w(rev-parse HEAD), cd: work)
  end

  # A host converged to the first commit of its mirror's main, with the kit of an operator's converge.
  defp host(dir) do
    LagrangeHost.LoopHostCase.write_bins(dir, %{"uvx" => @uvx})
    mirror = Path.join(dir, "demo.git")
    work = Path.join(dir, "work")
    git(~w(init --bare --initial-branch=main #{mirror}))
    git(~w(init --initial-branch=main #{work}))

    base =
      commit(work, %{
        @role_file => "one",
        @paths => File.read!(Path.join(LagrangeHost.priv(), "ansible/converge.paths")),
        "services.env" => "A=1\n",
        "lib/a.ex" => "a"
      })

    File.mkdir_p!(Path.join(dir, "kit/ansible"))
    File.write!(Path.join(dir, "kit/ansible/tools.pin"), "ANSIBLE_CORE=9.9.9\n")
    File.mkdir_p!(Path.join(dir, "state/request"))
    File.write!(Path.join(dir, "source"), "commit #{base}\nref x\ntags base,loop_host\n")
    File.write!(Path.join(dir, "record"), "")
    %{dir: dir, mirror: mirror, work: work, base: base}
  end

  defp land(host, files) do
    sha = commit(host.work, files)
    git(~w(push #{host.mirror} main), cd: host.work)
    ask(host, sha)
    sha
  end

  defp ask(host, sha), do: File.write!(Path.join(host.dir, "state/request/sha"), sha <> "\n")

  defp run(%{dir: dir} = host, env \\ [], helper \\ @helper) do
    System.cmd("bash", [helper, host.mirror, "demo"],
      stderr_to_stdout: true,
      env:
        [
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_SELF_CONVERGE_KIT", Path.join(dir, "kit")},
          {"LAGRANGE_SELF_CONVERGE_STATE", Path.join(dir, "state")},
          {"LAGRANGE_SOURCE_FILE", Path.join(dir, "source")},
          {"LAGRANGE_VERDICT", @verdict},
          {"LAGRANGE_VERDICTS", Path.join(dir, "stream.jsonl")},
          {"STUB_RECORD", Path.join(dir, "record")},
          {"STUB_ADVANCE", Path.join(dir, "advance")},
          {"STUB_REQUEST", Path.join(dir, "state/request/sha")}
        ] ++ env
    )
  end

  defp plays(host),
    do: host.dir |> Path.join("record") |> File.read!() |> String.split("\n", trim: true)

  defp ended(host) do
    host.dir
    |> Path.join("stream.jsonl")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
    |> Enum.filter(&(&1["row"] == "verdict"))
    |> Enum.map(&{&1["commit"], &1["status"], &1["failed"]})
  end

  @tag scenario: "deployment/FR-12260/S1"
  test "a landed role runs the kept play with the roles of that commit", %{tmp_dir: dir} do
    host = host(dir)
    sha = land(host, %{@role_file => "two"})

    assert {_, 0} = run(host)

    assert [play] = plays(host)

    assert play =~
             ~r{^two \S*/kit/ansible --from ansible-core==9\.9\.9 ansible-playbook site\.yml}

    assert play =~ "-l demo"

    # Not the first Python on uvx's PATH, which is in root's cache and fails each `become_user` task.
    assert play =~ "ansible_python_interpreter=/usr/bin/python3"
    assert play =~ "--tags base,loop_host"
    assert play =~ ~s("commit": "#{sha}")
    assert ended(host) == [{sha, "green", []}]
    assert File.read!(Path.join(dir, "state/done")) == sha <> "\n"
    refute File.exists?(Path.join(dir, "state/request/sha"))
    refute File.exists?(Path.join(dir, "state/src/lib"))
  end

  @tag scenario: "deployment/FR-12260/S1"
  test "a landed fix of the helper itself runs that landing", %{tmp_dir: dir} do
    host = host(dir)
    installed = Path.join(dir, "bin/lagrange-self-converge")
    File.cp!(@helper, installed)

    fixed =
      String.replace(
        File.read!(@helper),
        "ansible-playbook site.yml",
        "ansible-playbook fixed.yml"
      )

    sha =
      land(host, %{@role_file => "two", (@role_dir <> "/files/lagrange-self-converge") => fixed})

    assert {_, 0} = run(host, [], installed)
    assert [play] = plays(host)
    assert play =~ "ansible-playbook fixed.yml"
    assert ended(host) == [{sha, "green", []}]
    assert File.read!(installed) == fixed
  end

  @tag scenario: "deployment/FR-12260/S7"
  test "a host that names other tags plays those alone", %{tmp_dir: dir} do
    host = host(dir)
    land(host, %{@role_file => "two"})

    assert {_, 0} = run(host, [{"LAGRANGE_SELF_CONVERGE_TAGS", "lane_gate"}])
    assert [play] = plays(host)
    assert play =~ ~r{--tags lane_gate$}
  end

  @tag scenario: "deployment/FR-12260/S8"
  test "the landed converge.paths says what a converge writes", %{tmp_dir: dir} do
    host = host(dir)
    lane_gate = [{"LAGRANGE_SELF_CONVERGE_TAGS", "lane_gate"}]
    first = land(host, %{@paths => "lib\n"})
    assert {_, 0} = run(host, lane_gate)
    assert plays(host) == []
    assert File.read!(Path.join(dir, "source")) =~ "commit #{first}\n"

    land(host, %{"lib/a.ex" => "b"})
    assert {_, 0} = run(host, lane_gate)
    assert length(plays(host)) == 1

    sha = land(host, %{@paths => ""})
    assert {out, 1} = run(host, lane_gate)
    assert out =~ "no converge.paths"
    assert List.last(ended(host)) == {sha, "red", ["paths"]}
  end

  @tag scenario: "deployment/FR-12260/S2"
  test "a landing that changes no role brings the steward's checkout to it and moves the source record",
       %{tmp_dir: dir} do
    host = host(dir)
    sha = land(host, %{"lib/a.ex" => "b"})

    assert {_, 0} = run(host)

    assert [play] = plays(host)
    assert String.ends_with?(play, "--tags steward_checkout")
    assert play =~ ~s("commit": "#{sha}")

    assert File.read!(Path.join(dir, "source")) ==
             "commit #{sha}\nref main\ntags base,loop_host\n"

    assert ended(host) == [{sha, "green", []}]
  end

  @tag scenario: "deployment/FR-12260/S3"
  test "a commit main lacks and one behind the converged commit are refused", %{tmp_dir: dir} do
    host = host(dir)
    land(host, %{@role_file => "two"})
    unlanded = commit(host.work, %{@role_file => "three"})
    git(~w(push #{host.mirror} HEAD:lane/x), cd: host.work)

    ask(host, unlanded)
    assert {out, 1} = run(host)
    assert out =~ "main does not hold it"

    land(host, %{@role_file => "four"})
    assert {_, 0} = run(host)

    ask(host, host.base)
    assert {out, 1} = run(host)
    assert out =~ "does not descend"

    ask(host, "$(touch #{dir}/pwned)")
    assert {_, 1} = run(host)

    assert length(plays(host)) == 1
    assert [{^unlanded, "red", ["main"]}, _, {_, "red", ["ancestry"]}] = ended(host)
  end

  @tag scenario: "deployment/FR-12260/S4"
  test "a failed play is red and the next landing starts from the same commit", %{tmp_dir: dir} do
    host = host(dir)
    sha = land(host, %{@role_file => "two"})

    assert {out, 1} = run(host, [{"STUB_EXIT", "2"}])
    assert out =~ "no space"
    assert ended(host) == [{sha, "red", ["play"]}]
    assert File.read!(Path.join(dir, "source")) =~ host.base

    next = land(host, %{"lib/a.ex" => "c"})
    assert {_, 0} = run(host)
    assert [_, play] = plays(host)
    assert play =~ next
  end

  @tag scenario: "deployment/FR-12260/S5"
  test "a landing during the play costs one more run at the newest commit", %{tmp_dir: dir} do
    host = host(dir)
    first = land(host, %{@role_file => "two"})
    last = land(host, %{@role_file => "three"})
    File.write!(Path.join(dir, "advance"), last <> "\n")
    ask(host, first)

    assert {_, 0} = run(host)
    assert Enum.map(plays(host), &binary_part(&1, 0, 3)) == ["two", "thr"]
    assert ended(host) == [{first, "green", []}, {last, "green", []}]
  end

  @tag scenario: "deployment/FR-12261/S3"
  test "the unit carries the tags of the host, base and loop_host by default" do
    {:ok, defaults} = YamlElixir.read_from_file(Path.join(@role, "defaults/main.yml"))
    assert defaults["lagrange_loop_self_converge_tags"] == "base,loop_host"

    assert File.read!(Path.join(@role, "templates/lagrange-self-converge.service.j2")) =~
             "\nEnvironment=LAGRANGE_SELF_CONVERGE_TAGS={{ lagrange_loop_self_converge_tags }}\n"
  end

  # Ansible's copy writes a new file and renames it over the old one, unless a task asks for unsafe writes.
  @tag scenario: "deployment/FR-12270/S2"
  test "every gate script is replaced by a rename" do
    tasks = gate_copies()
    srcs = for {src, _} <- tasks, do: src
    assert Enum.all?(~w(lagrange-lane-gate lagrange-mix-seat lagrange-seat-fetch), &(&1 in srcs))
    for {src, task} <- tasks, do: refute(task["ansible.builtin.copy"]["unsafe_writes"], src)
  end

  defp gate_copies do
    {:ok, tasks} = YamlElixir.read_from_file(Path.join(@role, "tasks/checkouts.yml"))

    for %{"ansible.builtin.copy" => %{"src" => src}, "tags" => ["lane_gate"]} = task <- tasks,
        do: {src, put_in(task, ["ansible.builtin.copy", "src"], Path.join([@role, "files", src]))}
  end

  # The real tasks: the hook of the mirror, the kit and the units.
  describe "the role" do
    @describetag :local_play

    @repos [%{"name" => "demo", "branch" => "main"}, %{"name" => "other", "branch" => "main"}]

    defp converge(dir, name, vars \\ %{}) do
      LagrangeHost.LoopHostCase.write_bins(dir, %{
        "systemctl" => "#!/bin/sh\necho \"systemctl $*\" >> \"$STUB_LOG\"\n"
      })

      File.mkdir_p!(Path.join(dir, "units"))

      LagrangeHost.LoopHostCase.play(
        dir,
        %{
          "lagrange_loop_group" => group(),
          "lagrange_loop_owner" => %{"name" => user()},
          "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
          "lagrange_loop_mirror_owner" => user(),
          "lagrange_loop_key_owner" => user(),
          "lagrange_loop_mirror_root_group" => group(),
          "lagrange_loop_repos" => @repos,
          "lagrange_loop_self_converge" => name,
          "lagrange_loop_self_converge_bin" => Path.join(dir, "bin/lagrange-self-converge"),
          "lagrange_loop_self_converge_kit" => Path.join(dir, "kit"),
          "lagrange_loop_self_converge_state" => Path.join(dir, "state"),
          "lagrange_loop_self_converge_units" => Path.join(dir, "units"),
          "lagrange_loop_self_converge_owner" => user()
        }
        |> Map.merge(vars),
        ["mirrors.yml", "self_converge.yml"],
        [{"STUB_LOG", Path.join(dir, "log")}]
      )
    end

    defp push(dir, name) do
      work = Path.join(dir, "w-" <> name)
      git(~w(init --initial-branch=main #{work}))
      git(~w(commit --allow-empty -m first), cd: work)
      git(["push", Path.join(dir, "srv/git/#{name}.git"), "main"], cd: work)
      git(~w(rev-parse HEAD), cd: work)
    end

    @tag scenario: "deployment/FR-12261/S1"
    test "leaves the play, its values and the units, and the hook asks for a landing",
         %{tmp_dir: dir} do
      {out, status} = converge(dir, "demo")
      assert status == 0, out

      assert File.exists?(Path.join(dir, "kit/ansible/play.yml"))
      vars = dir |> Path.join("kit/vars.json") |> File.read!() |> JSON.decode!()
      assert vars["lagrange_loop_repos"] == @repos

      assert File.read!(Path.join(dir, "units/lagrange-self-converge.path")) =~
               "state/request/sha"

      assert File.read!(Path.join(dir, "units/lagrange-self-converge.service")) =~
               "/srv/git/demo.git localhost"

      assert File.read!(Path.join(dir, "units/lagrange-self-converge.service")) =~
               "LAGRANGE_SELF_CONVERGE_TAGS=base,loop_host\n"

      assert File.read!(Path.join(dir, "log")) =~ "enable --now lagrange-self-converge.path"

      push(dir, "other")
      refute File.exists?(Path.join(dir, "state/request/sha"))
      sha = push(dir, "demo")
      assert File.read!(Path.join(dir, "state/request/sha")) == sha <> "\n"
    end

    @tag scenario: "deployment/FR-12261/S3"
    test "a host that only checks gets the same unit with its own tags", %{tmp_dir: dir} do
      {out, status} = converge(dir, "demo", %{"lagrange_loop_self_converge_tags" => "lane_gate"})
      assert status == 0, out

      assert File.read!(Path.join(dir, "units/lagrange-self-converge.service")) =~
               "LAGRANGE_SELF_CONVERGE_TAGS=lane_gate\n"

      assert File.exists?(Path.join(dir, "bin/lagrange-self-converge"))
    end

    # bash reads a script as it runs it, so one written over in place would go on with the new text.
    @tag scenario: "deployment/FR-12270/S1"
    test "a run in progress ends on the gate scripts it started with", %{tmp_dir: dir} do
      copies = gate_copies()
      bin = LagrangeHost.LoopHostCase.write_bins(dir, %{})
      {_, 0} = System.cmd("mkfifo", [Path.join(dir, "up")])

      runs =
        for {src, _} <- copies do
          File.write!(
            Path.join(bin, src),
            "echo up > #{dir}/up\nread -r _ < #{dir}/go.#{src}\necho old\n"
          )

          {_, 0} = System.cmd("mkfifo", [Path.join(dir, "go." <> src)])
          run = Task.async(fn -> System.cmd("bash", [Path.join(bin, src)]) end)
          {"up\n", 0} = System.cmd("cat", [Path.join(dir, "up")])
          {src, run}
        end

      {out, status} =
        LagrangeHost.LoopHostCase.run_play(
          dir,
          %{
            "lagrange_loop_prepush_owner" => user(),
            "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
            "lagrange_loop_git_maintain" => Path.join(bin, "lagrange-git-maintain")
          },
          Enum.map(copies, &elem(&1, 1)),
          []
        )

      assert status == 0, out

      for {src, run} <- runs do
        assert File.read!(Path.join(bin, src)) == File.read!(Path.join([@role, "files", src]))
        File.write!(Path.join(dir, "go." <> src), "go\n")
        assert Task.await(run) == {"old\n", 0}
      end
    end

    @tag scenario: "deployment/FR-12260/S6"
    test "a pusher who may not write the request asks for nothing", %{tmp_dir: dir} do
      {_, 0} = converge(dir, "demo")
      File.chmod!(Path.join(dir, "state/request"), 0o555)
      push(dir, "demo")
      refute File.exists?(Path.join(dir, "state/request/sha"))
      File.chmod!(Path.join(dir, "state/request"), 0o755)
    end

    @tag scenario: "deployment/FR-12261/S2"
    test "an empty name stops the path unit and asks for nothing", %{tmp_dir: dir} do
      {out, status} = converge(dir, "")
      assert status == 0, out
      assert File.read!(Path.join(dir, "log")) =~ "disable --now lagrange-self-converge.path"
      push(dir, "demo")
      refute File.exists?(Path.join(dir, "state"))
    end
  end
end
