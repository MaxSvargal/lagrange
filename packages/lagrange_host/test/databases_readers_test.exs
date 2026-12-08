# protects: a named host account reads the databases its row lists through its peer login, holds connect, usage and select only, now and on tables the owner creates later, and every transaction it opens is read-only (deployment/FR-2233/S1); a row marked absent drops its grants and login (deployment/FR-2233/S2); an account or database the host lacks is skipped with a message, never a failure (deployment/FR-2233/S3)
defmodule LagrangeHost.DatabasesReadersTest do
  use ExUnit.Case, async: true

  @role Path.join(LagrangeHost.package_roles(), "databases")
  @tasks Path.join(@role, "tasks/db_readers.yml")
  @main Path.join(@role, "tasks/main.yml")
  @defaults Path.join(@role, "defaults/main.yml")

  @write ~w(INSERT UPDATE DELETE TRUNCATE REFERENCES TRIGGER CREATE TEMPORARY TEMP USAGE,UPDATE ALL)

  defp tasks, do: YamlElixir.read_from_file!(@tasks)
  defp defaults, do: YamlElixir.read_from_file!(@defaults)
  defp task(name), do: Enum.find(tasks(), &(&1["name"] =~ name)) || flunk("no task #{name}")
  defp module(task, module), do: task["community.postgresql." <> module]

  describe "deployment/FR-2233/S1" do
    @describetag scenario: "deployment/FR-2233/S1"

    test "a reader connects, uses public and selects, now and on later tables, nothing else" do
      grants = defaults()["lagrange_db_reader_grants"]

      assert %{"privs" => "CONNECT"} = Enum.find(grants, &(&1["type"] == "database"))

      assert %{"privs" => "USAGE", "objs" => "public"} =
               Enum.find(grants, &(&1["type"] == "schema"))

      assert %{"privs" => "SELECT", "objs" => "ALL_IN_SCHEMA"} =
               Enum.find(grants, &(&1["type"] == "table"))

      assert ["SEQUENCES", "TABLES"] ==
               grants
               |> Enum.filter(&(&1["type"] == "default_privs"))
               |> Enum.map(& &1["objs"])
               |> Enum.sort()

      for grant <- grants, word <- @write do
        refute grant["privs"] |> String.split(",") |> Enum.member?(word), inspect(grant)
      end

      privs = module(task("connects to its databases and selects"), "postgresql_privs")
      assert privs["roles"] == "{{ item.0.0.account }}"
      assert privs["target_roles"] =~ "lagrange_db_reader_owners[item.0.1]"
      refute File.read!(@tasks) =~ "pg_read_all_data"
      assert defaults()["lagrange_db_readers"] == []
    end

    test "the login has no attribute and no password, and reads only by default" do
      login = module(task("peer login"), "postgresql_user")

      assert login["role_attr_flags"] ==
               "LOGIN,NOSUPERUSER,NOCREATEDB,NOCREATEROLE,NOREPLICATION,NOBYPASSRLS"

      refute Map.has_key?(login, "password")

      assert module(task("read-only by default"), "postgresql_query")["query"] =~
               "SET default_transaction_read_only = on"
    end

    test "the databases role runs the readers only when a row names one" do
      entry =
        YamlElixir.read_from_file!(@main)
        |> hd()
        |> Map.fetch!("block")
        |> Enum.find(&(&1["name"] =~ "readers"))

      assert entry["ansible.builtin.import_tasks"] == "db_readers.yml"
      assert entry["when"] == "lagrange_db_readers | length > 0"
      assert "db_readers" in entry["tags"]
    end
  end

  describe "deployment/FR-2233/S2" do
    @describetag scenario: "deployment/FR-2233/S2"

    test "a removed reader's grants are dropped in each database, then its login" do
      drop = task("grants are dropped")
      assert module(drop, "postgresql_query")["query"] == ~s(DROP OWNED BY "{{ item.0.account }}")
      assert module(task("login is dropped"), "postgresql_user")["state"] == "absent"

      assert task("still hold a role")["loop"] =~
               "selectattr('state', 'defined') | selectattr('state', 'equalto', 'absent')"

      assert task("Which reader accounts exist")["loop"] =~
               "selectattr('state', 'undefined')"
    end
  end

  describe "deployment/FR-2233/S3" do
    @describetag scenario: "deployment/FR-2233/S3"

    test "a missing account or database is skipped with a message" do
      assert task("Which reader accounts exist")["failed_when"] == false
      assert task("does not exist yet")["ansible.builtin.debug"]["msg"] =~ "does not exist yet"
      assert task("account the host lacks")["ansible.builtin.debug"]["msg"] =~ "skipped"

      assert task("connects to its databases and selects")["loop"] =~
               "selectattr('1', 'in', lagrange_db_reader_owners)"
    end
  end
end
