defmodule LagrangeHost.LoopCheckoutTest do
  @moduledoc "`deployment/FR-305`: a loop repository row's `checkout`, false for a mirror-only repository."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @defaults Path.join(LagrangeHost.package_roles(), "loop_host/defaults/main.yml")
  @account Path.join(LagrangeHost.package_roles(), "loop_host/tasks/account.yml")

  defp checkout_names(dir, rows) do
    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars_files: [#{@defaults}]
      vars:
        lagrange_loop_owner: {name: dev1}
      tasks:
        - ansible.builtin.set_fact:
            lagrange_loop_repos: #{JSON.encode!(rows)}
        - ansible.builtin.copy:
            content: "{{ lagrange_loop_checkout_repos | map(attribute='name') | join(',') }}"
            dest: #{dir}/names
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
    dir |> Path.join("names") |> File.read!() |> String.split(",", trim: true)
  end

  describe "deployment/FR-305/S1" do
    @describetag scenario: "deployment/FR-305/S1"
    @describetag subject: "deployment/FR-305/S1"

    test "a checkout: false row is left out of the checkouts and the account loop reads the list",
         %{tmp_dir: dir} do
      rows = [
        %{"name" => "lagrange"},
        %{"name" => "ash_sdui", "checkout" => false},
        %{"name" => "resher", "checkout" => true}
      ]

      assert checkout_names(dir, rows) == ["lagrange", "resher"]
      assert File.read!(@account) =~ "lagrange_loop_checkout_repos"
    end
  end

  describe "deployment/FR-305/S2" do
    @describetag scenario: "deployment/FR-305/S2"
    @describetag subject: "deployment/FR-305/S2"

    defp check(checkout) do
      LagrangeHost.LoopRows.check(
        %{"name" => "dev1"},
        nil,
        [%{"name" => "ash_sdui", "checkout" => checkout}],
        [],
        "loop.yml"
      )
    end

    test "a checkout that is not a boolean is refused naming the row" do
      for value <- ["no", 0, nil, []] do
        assert {:error, message} = check(value)
        assert message =~ "ash_sdui" and message =~ "checkout"
      end
    end

    test "true and false pass" do
      assert {:ok, _rows} = check(true)
      assert {:ok, _rows} = check(false)
    end
  end
end
