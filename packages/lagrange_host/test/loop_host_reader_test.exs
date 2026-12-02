# protects: the read-only loop database role holds connect, usage and select only, now and on tables the owner creates later, and grants nothing that writes (deployment/FR-570/S1); its members are the loop operator and the pool users, a login that exists keeps its attributes and one made is a peer login with no password (deployment/FR-570/S2)
defmodule LagrangeHost.LoopHostReaderTest do
  use ExUnit.Case, async: true

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @tasks Path.join(@role, "tasks/reader.yml")
  @defaults Path.join(@role, "defaults/main.yml")
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @migrations Path.expand("../../lagrange_loop/priv/repo/migrations", __DIR__)

  # Tables of the loop database holding a credential column, which the reader must not see.
  # The columns were read from the migrations on 2026-12-03: none holds one.
  @excluded []
  @credential ~r/(password|secret|token|credential|private_key|api_key)/

  @write ~w(INSERT UPDATE DELETE TRUNCATE REFERENCES TRIGGER CREATE TEMPORARY TEMP ALL)

  defp tasks, do: YamlElixir.read_from_file!(@tasks)
  defp defaults, do: YamlElixir.read_from_file!(@defaults)

  defp task(name), do: Enum.find(tasks(), &(&1["name"] =~ name)) || flunk("no task #{name}")

  defp module(task, module), do: task["community.postgresql." <> module]

  describe "deployment/FR-570/S1" do
    @describetag scenario: "deployment/FR-570/S1"

    test "the reader is a group role with no attribute that connects and selects only" do
      role = module(task("a group role with no login"), "postgresql_user")
      assert role["role_attr_flags"] == "NOLOGIN,NOSUPERUSER,NOCREATEDB,NOCREATEROLE"
      assert role["name"] == "{{ lagrange_loop_reader }}"

      grants = defaults()["lagrange_loop_reader_grants"]

      assert %{"privs" => "CONNECT", "objs" => "lagrange_loop_{{ lagrange_loop_owner.name }}"} =
               Enum.find(grants, &(&1["type"] == "database"))

      assert %{"privs" => "USAGE", "objs" => "public"} =
               Enum.find(grants, &(&1["type"] == "schema"))

      assert %{"privs" => "SELECT"} = Enum.find(grants, &(&1["type"] == "table"))

      assert %{"privs" => "SELECT", "objs" => "TABLES"} =
               Enum.find(grants, &(&1["type"] == "default_privs"))

      refute Enum.any?(grants, &(&1["type"] in ["sequence", "function", "group"]))

      for grant <- grants, word <- @write do
        refute grant["privs"] |> String.split(",") |> Enum.member?(word), inspect(grant)
      end

      privs = module(task("reads its tables, nothing else"), "postgresql_privs")
      assert privs["roles"] == "{{ lagrange_loop_reader }}"
      assert task("reads its tables, nothing else")["loop"] == "{{ lagrange_loop_reader_grants }}"

      text = File.read!(@tasks)
      refute text =~ "pg_read_all_data"
    end

    test "no table of the loop database holds a credential column the reader would see" do
      columns =
        for file <- Path.wildcard(Path.join(@migrations, "*.exs")),
            [_, column] <- Regex.scan(~r/add[ (]+:([a-z_]+)/, File.read!(file)),
            uniq: true,
            do: column

      assert columns != []
      assert Enum.filter(columns, &(&1 =~ @credential)) == @excluded
    end

    test "with no reader named, the grants are revoked and the role dropped" do
      revoke = task("its grants are revoked")
      assert module(revoke, "postgresql_privs")["state"] == "absent"
      assert revoke["loop"] == "{{ lagrange_loop_reader_grants }}"

      drop = module(task("the reader role is dropped"), "postgresql_user")
      assert drop["state"] == "absent"
      assert drop["name"] == "{{ lagrange_loop_reader_former }}"
      assert defaults()["lagrange_loop_reader"] == ""
    end
  end

  describe "deployment/FR-570/S2" do
    @describetag scenario: "deployment/FR-570/S2"
    @describetag :local_play
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "the members follow the account list and an existing login keeps its attributes", %{
      tmp_dir: dir
    } do
      assert members(dir, "loopops", [%{"user" => "dev2"}]) == ["loopops", "dev2"]

      assert members(dir, "loopops", [%{"user" => "dev2"}, %{"user" => "dev3"}]) ==
               ["loopops", "dev2", "dev3"]

      assert members(dir, "", [%{"user" => "dev2"}]) == ["dev2"]

      login = module(task("member's login role, made when absent"), "postgresql_user")
      refute Map.has_key?(login, "role_attr_flags")
      refute Map.has_key?(login, "password")

      assert task("member's login role, made when absent")["loop"] =~
               "lagrange_loop_reader_present"

      member = module(task("holds the reader by membership"), "postgresql_membership")
      assert member["groups"] == ["{{ lagrange_loop_reader }}"]
      assert member["target_roles"] == "{{ lagrange_loop_reader_present }}"
      assert member["state"] == "present"
    end
  end

  defp members(dir, operator, claude) do
    vars = %{
      "lagrange_loop_owner" => %{"name" => "dev1"},
      "lagrange_loop_operator" => operator,
      "lagrange_loop_claude_accounts" => claude
    }

    File.write!(Path.join(dir, "vars.json"), JSON.encode!(vars))

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars_files: [@defaults, Path.join(dir, "vars.json")],
          tasks: [
            %{
              "ansible.builtin.copy" => %{
                "content" => "{{ lagrange_loop_reader_members | to_json }}",
                "dest" => Path.join(dir, "members.json")
              }
            }
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, 0} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
        cd: dir,
        stderr_to_stdout: true,
        env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
      )

    assert out =~ "ok=", out
    dir |> Path.join("members.json") |> File.read!() |> JSON.decode!()
  end
end
