# protects: deployment/FR-444 a role's include hands its tags to the tasks it loads, and
# `LagrangeHost.Playbook.untagged_includes/1` names each one that does not.
defmodule LagrangeHost.RoleIncludeTagsTest do
  use ExUnit.Case, async: true

  alias LagrangeHost.Playbook

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @manifest ~S"""
  %{
    roles: [{"r", ~w(r)}, {"q", ~w(q)}],
    parts: %{"r" => ["p"]}
  }
  """

  @r_main """
  - name: The first task
    ansible.builtin.debug: {msg: one}
  - name: An include with no apply
    ansible.builtin.include_tasks: inner.yml
  - name: A block
    block:
      - name: An include in the block naming another role's tag
        ansible.builtin.include_tasks:
          file: inner.yml
          apply:
            tags: [q]
    rescue:
      - name: An include in the rescue with the role's tag
        ansible.builtin.include_tasks:
          file: inner.yml
          apply:
            tags: [r]
  - name: An include with the role's tag and a narrower one
    ansible.builtin.include_tasks:
      file: inner.yml
      apply:
        tags: [r, narrow]
  """

  @p_main """
  - name: A part's include with its own tag only
    ansible.builtin.include_role:
      name: q
      apply:
        tags: [p]
  - name: A part's include with its includer's tag
    ansible.builtin.include_tasks:
      file: inner.yml
      apply:
        tags: [r]
  """

  @inner """
  - name: The inner task
    ansible.builtin.debug: {msg: inner}
  """

  defp write_role(roles, role, files) do
    tasks = Path.join([roles, role, "tasks"])
    File.mkdir_p!(tasks)
    for {name, text} <- files, do: File.write!(Path.join(tasks, name), text)
  end

  describe "untagged_includes/1" do
    @tag scenario: "deployment/FR-444/S1"
    test "an include without its role's tag is named by file, line and role, in blocks too",
         %{tmp_dir: dir} do
      roles = Path.join(dir, "roles")
      File.mkdir_p!(roles)
      File.write!(Path.join(roles, "roles.exs"), @manifest)
      write_role(roles, "r", %{"main.yml" => @r_main, "inner.yml" => @inner})
      write_role(roles, "q", %{"main.yml" => @inner})
      write_role(roles, "p", %{"main.yml" => @p_main, "inner.yml" => @inner})

      r_main = Path.join(roles, "r/tasks/main.yml")

      assert Enum.sort(Playbook.untagged_includes([roles])) == [
               {Path.join(roles, "p/tasks/main.yml"), 2, "p"},
               {r_main, 4, "r"},
               {r_main, 8, "r"}
             ]
    end
  end

  describe "the premise under the pinned ansible-core" do
    @describetag :local_play
    @describetag timeout: 300_000

    @tag scenario: "deployment/FR-444/S3"
    test "a role's tag reaches the tasks an include loads only through apply", %{tmp_dir: dir} do
      assert written?(Path.join(dir, "with"), "    apply:\n      tags: [fixture]\n")
      refute written?(Path.join(dir, "without"), "")
    end
  end

  defp written?(dir, apply) do
    roles = Path.join(dir, "roles")
    out = Path.join(dir, "out")

    write_role(roles, "fixture", %{
      "main.yml" => """
      - name: The inner tasks
        ansible.builtin.include_tasks:
          file: inner.yml
      #{apply}\
      """,
      "inner.yml" => """
      - name: The file the inner tasks write
        ansible.builtin.copy:
          content: written
          dest: "{{ fixture_out }}"
      """
    })

    plays = [
      %{
        hosts: "localhost",
        gather_facts: false,
        vars: %{fixture_out: out},
        tasks: [%{"ansible.builtin.import_role" => %{"name" => "fixture"}, "tags" => ["fixture"]}]
      }
    ]

    {log, 0} =
      LagrangeHost.LoopHostCase.run_play(
        dir,
        plays,
        [{"ANSIBLE_ROLES_PATH", roles}],
        ~w(--tags fixture)
      )

    assert log =~ "inner.yml", log
    File.exists?(out)
  end
end
