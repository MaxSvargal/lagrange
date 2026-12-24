defmodule LagrangeHost.LoopHostAgentShareTest do
  # protects: coding-loop/FR-1955 the loop_host role lets the steward read every
  # listed account's agent CLI session records for the health pass's agent share
  # check: execute down to each session tree, read on the tree (a default entry,
  # its directories and its files changed in the window), never write and
  # nothing beside the trees, naming an account it cannot grant; a later pass
  # touches only what changed since, the whole tree again after a day.
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @access Path.join(@role, "files/lagrange-agent-share-access")

  @setfacl ~S"""
  #!/bin/sh
  echo "$*" >> "$STUB_LOG"
  case "$*" in *bad/.claude*) echo "setfacl: Operation not supported" >&2; exit 1 ;; esac
  """

  defp grant(dir, accounts) do
    stub = Path.join(dir, "setfacl")
    File.write!(stub, @setfacl)
    File.chmod!(stub, 0o755)
    homes = Path.join(dir, "homes")

    for a <- ["dev1", "bad"], do: File.mkdir_p!(Path.join([homes, a, ".claude/projects/p"]))
    File.mkdir_p!(Path.join(homes, "dev1/.config/lagrange/claude/acc/projects/q"))
    File.write!(Path.join(homes, "dev1/.config/lagrange/claude/acc/.credentials.json"), "{}")
    File.write!(Path.join(homes, "dev1/.claude/projects/p/new.jsonl"), "")
    old = Path.join(homes, "dev1/.claude/projects/p/old.jsonl")
    File.write!(old, "")
    File.touch!(old, System.os_time(:second) - 86_400)
    File.mkdir_p!(Path.join(homes, "dev2"))
    {out, log} = pass(dir, accounts)
    {0, out, homes, log}
  end

  defp pass(dir, accounts) do
    log = Path.join(dir, "log")
    File.write!(log, "")

    {out, 0} =
      System.cmd(@access, ["steward", Path.join(dir, "homes"), "180" | accounts],
        env: [
          {"LAGRANGE_SETFACL", Path.join(dir, "setfacl")},
          {"STUB_LOG", log},
          {"RUNTIME_DIRECTORY", Path.join(dir, "run")}
        ],
        stderr_to_stdout: true
      )

    {out, log |> File.read!() |> String.split("\n", trim: true)}
  end

  @tag scenario: "coding-loop/FR-1955/S1"
  test "the steward gets read of each session tree and execute above it, never write", %{
    tmp_dir: dir
  } do
    {0, out, homes, log} = grant(dir, ["dev1"])
    h = Path.join(homes, "dev1")
    acc = "#{h}/.config/lagrange/claude/acc"

    assert out =~ "granted dev1"

    assert log == [
             "-m u:steward:--x #{h} #{h}/.claude",
             "-d -m u:steward:r-X #{h}/.claude/projects",
             "-m u:steward:r-X #{h}/.claude/projects #{h}/.claude/projects/p #{h}/.claude/projects/p/new.jsonl",
             "-m u:steward:--x #{h} #{h}/.config #{h}/.config/lagrange #{h}/.config/lagrange/claude #{acc}",
             "-d -m u:steward:r-X #{acc}/projects",
             "-m u:steward:r-X #{acc}/projects #{acc}/projects/q"
           ]

    refute Enum.any?(log, &(&1 =~ ~r/u:steward:.w/ or &1 =~ "credentials"))
  end

  @tag scenario: "deployment/FR-9365/S1"
  test "a later pass touches only what changed since, and the whole tree once a day", %{
    tmp_dir: dir
  } do
    {0, _out, homes, first} = grant(dir, ["dev1"])
    tree = Path.join(homes, "dev1/.claude/projects")

    assert {out, []} = pass(dir, ["dev1"])
    assert out =~ "granted dev1"

    File.mkdir_p!("#{tree}/p/s")
    File.write!("#{tree}/p/s/sub.jsonl", "")
    {_out, [changed]} = pass(dir, ["dev1"])
    ["-m", "u:steward:r-X" | paths] = String.split(changed)
    assert Enum.uniq(Enum.sort(paths)) == ["#{tree}/p", "#{tree}/p/s", "#{tree}/p/s/sub.jsonl"]

    File.write!("#{tree}/p/old.jsonl", "resumed")
    assert {_out, [resumed]} = pass(dir, ["dev1"])
    assert resumed == "-m u:steward:r-X #{tree}/p/old.jsonl"

    File.mkdir_p!(Path.join(homes, "dev2/.claude/projects/r"))
    {out, added} = pass(dir, ["dev1", "dev2"])
    assert out =~ "granted dev2"
    assert List.last(added) =~ "#{homes}/dev2/.claude/projects/r"
    refute Enum.any?(added, &(&1 =~ "dev1"))

    for full <- Path.wildcard(Path.join(dir, "run/.agent-share*.full"), match_dot: true),
        do: File.touch!(full, System.os_time(:second) - 90_000)

    {_out, daily} = pass(dir, ["dev1"])
    assert Enum.any?(daily, &(&1 =~ "#{tree}/p/new.jsonl")), inspect(first)
  end

  @tag scenario: "deployment/FR-9365/S2"
  test "a tree whose grant failed is granted by the next pass", %{tmp_dir: dir} do
    {0, _out, _homes, _log} = grant(dir, ["bad"])
    File.write!(Path.join(dir, "setfacl"), "#!/bin/sh\necho \"$*\" >> \"$STUB_LOG\"\n")
    assert {out, [_above, _default, _walk]} = pass(dir, ["bad"])
    assert out =~ "granted bad"
  end

  @tag scenario: "coding-loop/FR-1955/S1"
  test "an account that cannot be granted is named and the others still are", %{tmp_dir: dir} do
    {0, out, _homes, _log} = grant(dir, ["bad", "dev2", "dev1"])

    assert out =~ "unread bad: setfacl: Operation not supported"
    assert out =~ ~r/unread dev2: no session records under .*dev2/
    assert out =~ "granted dev1"
  end

  @tag scenario: "coding-loop/FR-1955/S1"
  test "the probe service grants beside the pass, and the pass runs the share check" do
    service = File.read!(Path.join(@role, "templates/lagrange-health.service.j2"))
    probe = File.read!(Path.join(@role, "templates/lagrange-health-probe.service.j2"))

    assert probe =~
             "ExecStartPre=+{{ lagrange_agent_share_access_script }} {{ lagrange_steward_account }} " <>
               "{{ lagrange_agent_share_home_root }} {{ lagrange_agent_share_minutes }} " <>
               "{{ lagrange_agent_share_accounts | join(' ') }}\n"

    assert service =~ "{% if lagrange_agent_share_enabled | bool %} --agent-share{% endif %}"
    tasks = File.read!(Path.join(@role, "tasks/health.yml"))
    assert tasks =~ "src: lagrange-agent-share-access\n"
  end
end
