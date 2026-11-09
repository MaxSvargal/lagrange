defmodule LagrangeHost.HostOwnerOptionalTest do
  @moduledoc "`deployment/FR-230/S4`: a product alone is host and tenant, so no role reads `lagrange_host_owner` without a fallback."
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)

  @tag scenario: "deployment/FR-230/S4"
  test "each role reads lagrange_host_owner with a default or behind a defined test" do
    bare =
      for file <-
            Path.wildcard(
              Path.join(@root, "packages/*/priv/ansible/roles/*/{tasks,templates}/**/*")
            ),
          File.regular?(file),
          {line, number} <- Enum.with_index(String.split(File.read!(file), "\n"), 1),
          Regex.match?(~r/\blagrange_host_owner\b(?!\s*\|\s*default|\s+is\s)/, line),
          do: "#{Path.relative_to(file, @root)}:#{number}"

    assert bare == []
  end
end
