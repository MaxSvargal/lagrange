defmodule LagrangeHost.ReleaseEnvTaskTest do
  @moduledoc "A failed write of the release environment reports why, in a dry run too, without a secret."
  use ExUnit.Case, async: true

  @tasks Path.expand("../priv/ansible/roles/platform/tasks/release_env.yml", __DIR__)

  test "the censored write is rescued under the play's check-mode ignore_errors" do
    tasks = YamlElixir.read_from_file!(@tasks)

    assert %{"block" => [changes, _names, write], "rescue" => [render, conflict, why]} =
             Enum.find(tasks, &is_list(&1["block"]))

    assert template?(write)

    for censored <- [changes, write] do
      assert censored["no_log"] == true
      assert censored["ignore_errors"] == false
    end

    valueless = render["vars"]["lagrange_env_valueless"]
    assert render["ansible.builtin.assert"]["that"] =~ "template_vars=lagrange_env_valueless"

    for {name, value} <- valueless do
      assert name in ~w(lagrange_secret_values lagrange_env_existing)
      assert value =~ "dict(#{name} | zip_longest([], fillvalue=''))"
    end

    assert conflict["ignore_errors"] == false
    assert conflict["when"] =~ "RenameConflict"
    refute why["no_log"]
    assert why["ansible.builtin.fail"]["msg"] =~ "regex_search('^[A-Za-z]+(?=: )')"
  end

  defp template?(task), do: Map.has_key?(task, "ansible.builtin.template")
end
