# protects: a molecule prepare that installs the pinned PostgreSQL major installs it at the services.env version, so a newer PGDG release cannot move the scenario off the pinned version the converge is meant to prove (deployment/FR-053)
defmodule LagrangeHost.MoleculePreparePinsTest do
  @moduledoc """
  The databases role installs `postgresql-<major>=<LAGRANGE_POSTGRES_APT>` and keeps a newer
  package it finds. A prepare playbook that installs the pinned major without the pinned
  version takes whatever PGDG serves that day, and the scenario stops proving the pin on the
  next minor release. Each prepare is read here, without a container.
  """
  use ExUnit.Case, async: true

  @molecule Path.expand("../priv/ansible/molecule", __DIR__)
  @services Path.expand("../../../services.env", __DIR__)

  test "every prepare installs the pinned PostgreSQL major only at a version" do
    major = pinned_major()
    prepares = Path.wildcard(Path.join(@molecule, "*/prepare.yml"))
    assert prepares != []

    unpinned =
      for path <- prepares,
          {line, n} <- Enum.with_index(File.read!(path) |> String.split("\n"), 1),
          not String.starts_with?(String.trim_leading(line), "#"),
          token <- unpinned_tokens(line, major),
          do: "#{Path.relative_to(path, @molecule)}:#{n}: #{token}"

    assert unpinned == [],
           "install the pinned major at {{ lagrange_postgres_apt }}:\n" <>
             Enum.join(unpinned, "\n")
  end

  test "the pg-upgrade image takes the pinned major only at a build argument the scenario passes" do
    major = pinned_major()
    path = Path.expand("../priv/molecule/Dockerfile.pg-upgrade", __DIR__)
    text = File.read!(path)

    unpinned =
      for {line, n} <- Enum.with_index(String.split(text, "\n"), 1),
          not String.starts_with?(String.trim_leading(line), "#"),
          token <- unpinned_tokens(line, major),
          do: "Dockerfile.pg-upgrade:#{n}: #{token}"

    assert unpinned == [],
           "download the pinned major at $POSTGRES_APT:\n" <> Enum.join(unpinned, "\n")

    assert text =~ ~r/^ARG POSTGRES_APT$/m
    assert text =~ ~r/^ARG PGVECTOR_APT$/m
    assert text =~ "postgresql-#{major}=${POSTGRES_APT}"
    assert text =~ "postgresql-#{major}-pgvector=${PGVECTOR_APT}"

    scenario = File.read!(Path.expand("pg_upgrade_scenario_test.exs", __DIR__))
    assert scenario =~ "~w(POSTGRES_APT PGVECTOR_APT)"
    assert scenario =~ ~S|"--build-arg", "#{name}=#{value}"|
  end

  test "an unpinned install of the pinned major is found, a pinned one and another major are not" do
    assert unpinned_tokens("apt-get install -y postgresql-17 postgresql-18", "18") == [
             "postgresql-18"
           ]

    assert unpinned_tokens("  - postgresql-client-18", "18") == ["postgresql-client-18"]

    assert unpinned_tokens("postgresql-{{ major }} postgresql-client-{{ major }}=1", "18") ==
             ["postgresql-{{ major }}"]

    assert unpinned_tokens("postgresql-18=18.6-1 postgresql-client-18=18.6-1", "18") == []
    assert unpinned_tokens("postgresql-{{ m }}={{ lagrange_postgres_apt }}", "18") == []
    assert unpinned_tokens("postgresql-common postgresql-18-pgvector=0.8.7", "18") == []
  end

  defp unpinned_tokens(line, major) do
    ~r/postgresql-(?:client-)?(?:#{major}|\{\{[^}]*\}\})(?![\w.={-])/
    |> Regex.scan(line)
    |> List.flatten()
  end

  defp pinned_major do
    [_, version] = Regex.run(~r/^LAGRANGE_POSTGRES_VERSION=(\S+)$/m, File.read!(@services))
    version |> String.split(".") |> hd()
  end
end
