defmodule LagrangeHost.LoopRepoEnvTest do
  @moduledoc "`deployment/FR-301`: a loop repository row's `env`, in its loop unit's environment."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @tasks Path.join(LagrangeHost.package_roles(), "loop_host/tasks/repo_env.yml")
  @unit "lagrange-loop-resher.service"

  defp id(flag), do: "id" |> System.cmd([flag]) |> elem(0) |> String.trim()

  defp converge(dir, row) do
    home = Path.join(dir, "home")
    File.mkdir_p!(Path.join(home, ".config/lagrange"))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_repo: #{JSON.encode!(row)}
        lagrange_repo_name: resher
        lagrange_repo_unit: #{@unit}
        lagrange_acct_home: #{home}
        lagrange_acct_uid: "#{id("-u")}"
        lagrange_acct_gid: "#{id("-g")}"
      tasks:
        - ansible.builtin.import_tasks: #{@tasks}
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml),
        cd: dir,
        stderr_to_stdout: true,
        env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
      )

    assert status == 0, out
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    {home, String.to_integer(n)}
  end

  describe "deployment/FR-301/S1" do
    @describetag scenario: "deployment/FR-301/S1"
    @describetag subject: "deployment/FR-301/S1"

    test "a row's env reaches its unit through an env file only the owner reads",
         %{tmp_dir: dir} do
      env = %{
        "RESHER_LOOP_PUSH" => 1,
        "MIX_TEST_PARTITION" => "_dev1",
        "LAGRANGE_LOOP_DATABASE_URL" =>
          "ecto://dev1@localhost/resher_loop?socket_dir=/var/run/postgresql"
      }

      {home, changed} = converge(dir, %{"name" => "resher", "env" => env})
      file = Path.join(home, ".config/lagrange/resher.env")
      dropin = Path.join(home, ".config/systemd/user/#{@unit}.d/20-row-env.conf")

      assert changed > 0

      assert file |> File.read!() |> String.split("\n", trim: true) |> Enum.sort() == [
               ~s(LAGRANGE_LOOP_DATABASE_URL="ecto://dev1@localhost/resher_loop?socket_dir=/var/run/postgresql"),
               ~s(MIX_TEST_PARTITION="_dev1"),
               ~s(RESHER_LOOP_PUSH="1")
             ]

      %File.Stat{mode: mode, uid: uid} = File.stat!(file)
      assert Bitwise.band(mode, 0o777) == 0o640
      assert to_string(uid) == id("-u")

      assert File.read!(dropin) =~
               "\n[Service]\nEnvironmentFile=#{file}\nEnvironment=LAGRANGE_LOOP_ROW_ENV=#{file}\n"

      assert {_, 0} = converge(dir, %{"name" => "resher", "env" => env})

      {_, changed} = converge(dir, %{"name" => "resher"})
      assert changed > 0
      refute File.exists?(file)
      refute File.exists?(dropin)
    end
  end

  describe "deployment/FR-301/S2" do
    @describetag scenario: "deployment/FR-301/S2"
    @describetag subject: "deployment/FR-301/S2"

    defp check(env) do
      LagrangeHost.LoopRows.check(
        %{"name" => "dev1"},
        nil,
        [%{"name" => "resher", "branch" => "main", "env" => env}],
        [],
        "loop.yml"
      )
    end

    test "an env key that names a credential, or a URL holding a password, is refused without its value" do
      for {env, words} <- [
            {%{"GITHUB_TOKEN" => "ghp_hunter2"}, ["resher", "GITHUB_TOKEN"]},
            {%{"DB_PASSWORD" => "hunter2"}, ["resher", "DB_PASSWORD"]},
            {%{"LAGRANGE_LOOP_DATABASE_URL" => "ecto://dev1:hunter2@localhost/db"},
             ["resher", "LAGRANGE_LOOP_DATABASE_URL", "password"]},
            {%{"MULTI" => "a\nb"}, ["resher", "MULTI"]},
            {["RESHER_LOOP_PUSH=1"], ["resher", "env"]}
          ] do
        assert {:error, message} = check(env)
        for word <- words, do: assert(message =~ word, message)
        refute message =~ "hunter2"
      end
    end

    test "names and values a loop needs pass" do
      assert {:ok, _rows} =
               check(%{
                 "RESHER_LOOP_PUSH" => 1,
                 "MIX_TEST_PARTITION" => "_dev1",
                 "LAGRANGE_LOOP_DATABASE_URL" => "ecto://dev1@localhost/resher_loop"
               })
    end
  end
end
