defmodule Ops.Gates.SourceRules.UnlistedSandbox do
  @moduledoc """
  Only hosting's provisioning builds a listed sandbox (`hosting/FR-001`):
  reconciliation destroys a listed sandbox no hosting record names. A struct
  that names a `template_ref` and no `mechanism_ref` builds a sandbox to start;
  outside `provision.ex` it sets `listed: false`. A struct naming the
  `mechanism_ref` is a handle to one already running.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @provision "packages/lagrange_hosting/lib/lagrange/hosting/provision.ex"

  @impl true
  def rules do
    [
      only_in(
        "unlisted_sandbox",
        ["packages/*/lib/**/*.ex"],
        code(ast(&listed_build?/1)),
        [@provision],
        "builds a sandbox without `listed: false`; reconciliation would destroy it (`hosting/FR-001`)"
      )
    ]
  end

  defp listed_build?({:%, _, [{:__aliases__, _, name}, {:%{}, _, fields}]})
       when name in [[:ExSandbox, :Sandbox], [:Sandbox]] and is_list(fields) do
    Keyword.keyword?(fields) and Keyword.has_key?(fields, :template_ref) and
      not Keyword.has_key?(fields, :mechanism_ref) and Keyword.get(fields, :listed) != false
  end

  defp listed_build?(_node), do: false
end
