defmodule LagrangeHost.LoopHostSessionStoreTest do
  # protects: deployment/FR-1672 the loop_host role makes one session store
  # for the pool, the owner's with the loop group and mode 2770, and links
  # every account's projects path to it, copying the sessions already there
  # open to the group and keeping the old directory; a second run changes
  # nothing.
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @helper Path.join(@role, "files/lagrange-session-store")

  defp link(projects, store),
    do: System.cmd("sh", [@helper, projects, store], stderr_to_stdout: true)

  describe "deployment/FR-1672/S1" do
    @describetag scenario: "deployment/FR-1672/S1"

    test "an account's projects path moves into the store, open to the group, once",
         %{tmp_dir: dir} do
      projects = Path.join(dir, "home/.claude/projects")
      project = Path.join(projects, "-work") |> tap(&File.mkdir_p!/1)
      File.chmod!(project, 0o700)
      File.write!(Path.join(project, "s1.jsonl"), "t")
      File.chmod!(Path.join(project, "s1.jsonl"), 0o600)
      store = Path.join(dir, "store") |> tap(&File.mkdir_p!/1)

      assert {"changed: " <> _, 0} = link(projects, store)

      assert {:ok, ^store} = File.read_link(projects)
      assert File.read!(Path.join([projects, "-work", "s1.jsonl"])) == "t"

      assert Bitwise.band(File.stat!(Path.join([store, "-work", "s1.jsonl"])).mode, 0o060) ==
               0o060

      assert Bitwise.band(File.stat!(Path.join(store, "-work")).mode, 0o2070) == 0o2070
      assert File.exists?(Path.join(dir, "home/.claude/projects.before-store/-work/s1.jsonl"))

      assert {"", 0} = link(projects, store)
    end

    test "an account with no projects path yet gets the link", %{tmp_dir: dir} do
      projects = Path.join(dir, "acct/projects")
      store = Path.join(dir, "store") |> tap(&File.mkdir_p!/1)

      assert {"changed: " <> _, 0} = link(projects, store)
      assert {:ok, ^store} = File.read_link(projects)
    end

    test "the role makes the store 2770 with the loop group and links every pool account" do
      tasks = File.read!(Path.join(@role, "tasks/sessions.yml"))

      assert tasks =~ ~s(mode: "2770")
      assert tasks =~ ~s(group: "{{ lagrange_loop_group }}")
      assert tasks =~ "/_loop/sessions"
      assert tasks =~ ~s("{{ item.dir or item.signin }}/projects")
      assert File.read!(Path.join(@role, "tasks/account.yml")) =~ "include_tasks: sessions.yml"
    end
  end
end
