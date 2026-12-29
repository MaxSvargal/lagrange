defmodule LagrangeHost.PlatformRoleDefaultsTest do
  @moduledoc "`deployment/FR-230/S1`: the tenant play runs the platform role without the databases role, so platform defines every databases default it reads."
  use ExUnit.Case, async: true

  @roles Path.join(LagrangeHost.priv(), "ansible/roles")

  defp names(file) do
    for [_, name] <- Regex.scan(~r/^([a-z_]+):/m, File.read!(file)), into: MapSet.new(), do: name
  end

  defp expressions(text) do
    List.flatten(
      Regex.scan(~r/\{\{.*?\}\}/s, text) ++ Regex.scan(~r/^\s*(?:when:|-)\s.*$/m, text)
    )
  end

  @tag scenario: "deployment/FR-230/S1"
  test "each databases default a platform task reads without a fallback is a platform default" do
    read =
      for file <- Path.wildcard(Path.join(@roles, "platform/{tasks,templates}/**/*")),
          File.regular?(file),
          expression <- expressions(File.read!(file)),
          name <- names(Path.join(@roles, "databases/defaults/main.yml")),
          Regex.match?(~r/\b#{name}\b(?!\s*\|\s*default)/, expression),
          into: MapSet.new(),
          do: name

    assert MapSet.difference(read, names(Path.join(@roles, "platform/defaults/main.yml"))) ==
             MapSet.new()
  end

  test "a default the role does not set raises, naming it" do
    assert is_binary(LagrangeHost.RoleDefaults.fetch!("loop_host", "lagrange_loop_mirror_root"))

    assert_raise KeyError, ~r/lagrange_loop_mirror_roots/, fn ->
      LagrangeHost.RoleDefaults.fetch!("loop_host", "lagrange_loop_mirror_roots")
    end
  end
end
