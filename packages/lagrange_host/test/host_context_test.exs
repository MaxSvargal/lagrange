defmodule LagrangeHost.HostContextTest do
  @moduledoc "`deployment/FR-286`, `deployment/FR-287`: each role variable has one default, and a role reading a host fact depends on `host_context`."
  use ExUnit.Case, async: true

  @packages Path.expand("../..", __DIR__)
  @context Path.join(LagrangeHost.package_roles(), "host_context")

  defp roles,
    do:
      Path.wildcard(Path.join(@packages, "*/priv/ansible/roles/*/")) |> Enum.filter(&File.dir?/1)

  defp defaults(role) do
    case File.read(Path.join(role, "defaults/main.yml")) do
      {:ok, text} -> for [_, name] <- Regex.scan(~r/^([a-z_][a-z0-9_]*):/m, text), do: name
      {:error, :enoent} -> []
    end
  end

  @tag scenario: "deployment/FR-286/S1"
  test "no variable is defaulted in two roles" do
    twice =
      roles()
      |> Enum.flat_map(fn role -> Enum.map(defaults(role), &{&1, Path.basename(role)}) end)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Enum.filter(fn {_, owners} -> length(owners) > 1 end)

    assert twice == []
  end

  @tag scenario: "deployment/FR-287/S1"
  test "a role reading a host fact lists host_context among its dependencies" do
    facts = Regex.compile!("\\b(" <> Enum.join(defaults(@context), "|") <> ")\\b")

    missing =
      for role <- roles(),
          Path.basename(role) != "host_context",
          role
          |> Path.join("{tasks,templates,defaults,handlers,vars}/**/*")
          |> Path.wildcard()
          |> Enum.any?(&(File.regular?(&1) and File.read!(&1) =~ facts)),
          not (File.read(Path.join(role, "meta/main.yml")) |> elem(1) |> to_string() =~
                 ~r/role: host_context$/m),
          do: Path.basename(role)

    assert missing == []
  end
end
