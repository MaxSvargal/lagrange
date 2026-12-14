# protects: deployment/FR-2627, the client keys the loop group shares belong to a system account that runs no ssh,
# so no account that uses one (root's health collector included) is refused it as an unprotected private key
defmodule LagrangeHost.LoopHostKeyOwnerTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")

  @shared_keys [
    {"tasks/fleet.yml", "The fleet key, owned"},
    {"tasks/check_hosts.yml", "The check-host key, owned"},
    {"tasks/mirrors.yml", "An installed forward key, owned"}
  ]

  defp tasks(file), do: YamlElixir.read_from_file!(Path.join(@role, file))

  # The 2026-12-10 refusal on 178: ssh will not use a key its own user owns when the group can read it.
  defp refused?(key) do
    {out, code} = System.cmd("ssh-keygen", ["-y", "-f", key], stderr_to_stdout: true)
    code != 0 and out =~ "UNPROTECTED PRIVATE KEY FILE"
  end

  @tag scenario: "deployment/FR-2627/S1"
  test "each shared client key is the key owner's, 0640 with the loop group, and the key owner runs nothing",
       %{tmp_dir: dir} do
    key = Path.join(dir, "fleet.key")
    {_, 0} = System.cmd("ssh-keygen", ["-q", "-t", "ed25519", "-N", "", "-f", key])
    File.chmod!(key, 0o640)
    assert refused?(key), "the oracle: a 0640 key its own user owns is refused"

    for {file, name} <- @shared_keys do
      task = Enum.find(tasks(file), &String.starts_with?(&1["name"], name))
      assert task, "#{file} holds no task #{name}"
      assert task["ansible.builtin.file"]["owner"] == "{{ lagrange_loop_key_owner }}", file
      assert task["ansible.builtin.file"]["group"] == "{{ lagrange_loop_group }}", file
      assert task["ansible.builtin.file"]["mode"] == "0640", file
    end

    defaults = YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))
    owner = defaults["lagrange_loop_key_owner"]

    refute owner in [
             "root",
             defaults["lagrange_loop_mirror_owner"],
             defaults["lagrange_loop_owner"]["name"]
           ]

    group = tasks("tasks/group.yml")

    account =
      Enum.find(group, &(&1["ansible.builtin.user"]["name"] == "{{ lagrange_loop_key_owner }}"))

    assert account["ansible.builtin.user"]["shell"] == "/usr/sbin/nologin"
    assert account["ansible.builtin.user"]["system"] == true

    reader =
      Enum.find(
        group,
        &(&1["ansible.builtin.user"]["name"] == "{{ lagrange_loop_mirror_owner }}")
      )

    assert reader["ansible.builtin.user"]["groups"] == "{{ lagrange_loop_group }}"
    assert reader["ansible.builtin.user"]["append"] == true
  end
end
