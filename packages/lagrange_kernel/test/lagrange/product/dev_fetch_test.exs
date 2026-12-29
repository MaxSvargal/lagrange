defmodule Lagrange.Product.DevFetchTest do
  @moduledoc "A dev `mix deps.get` fetches what a product's tests compile (`platform/FR-319`)."
  # Sync: node_global -- in_project changes the folder of the whole node, under the files still loading.
  use ExUnit.Case, async: false

  @packages Path.expand("../../../..", __DIR__)

  @tag subject: "platform/FR-319/S1"
  test "taking the test kit only: :test still fetches its stack in :dev" do
    fetched = dev_fetch("lagrange_test_kit_web")

    for dep <- [:phoenix_test, :phoenix_test_playwright, :ash_authentication_phoenix, :assent] do
      assert dep in fetched, "#{dep} is not fetched by a dev `mix deps.get`"
    end
  end

  @tag subject: "platform/FR-319/S3"
  test "gatehouse declares igniter for dev and test, so a product needs no line of its own" do
    assert :igniter in dev_fetch("gatehouse")
    assert :igniter in dev_fetch("gatehouse", :test)
  end

  defp dev_fetch(package, env \\ :dev) do
    path = Path.join(@packages, package)

    Mix.Project.in_project(String.to_atom(package), path, fn _module ->
      for dep <- Mix.Project.config()[:deps],
          {name, opts} = dep_options(dep),
          opts[:optional] != true,
          only = opts[:only] |> List.wrap(),
          only == [] or env in only,
          do: name
    end)
  end

  defp dep_options({name, opts}) when is_list(opts), do: {name, opts}
  defp dep_options({name, _requirement}), do: {name, []}
  defp dep_options({name, _requirement, opts}), do: {name, opts}
end
