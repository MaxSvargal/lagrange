defmodule LagrangeHost.HostNamesNoPackageTest do
  @moduledoc "The host toolkit names no other package (`deployment/FR-276/S2`)."
  use ExUnit.Case, async: true

  @root Path.expand("..", __DIR__)

  @gateway_allowed %{
    "lib/lagrange_host/report.ex" =>
      "the next-command rule for `lagrange-status`'s `gateway` item, whose unit the manifests name",
    "lib/lagrange_host/playbook.ex" =>
      "reads the manifests' `gateway:` key and emits the gateway plays (`deployment/FR-280/S1`)",
    "lib/mix/tasks/host.gateway.ex" => "the `mix host.run gateway` alias (design D4)",
    "lib/mix/tasks/host.probe.ex" =>
      "reports `lagrange-status`'s `gateway` item, whose unit the manifests name",
    "lib/mix/tasks/host.status.ex" => "documents `lagrange-status`'s `gateway` item",
    "priv/bin/accounts.sh" => "names the accounts the converge renders into accounts.env"
  }

  defp hits do
    files =
      Path.wildcard(Path.join(@root, "lib/**/*.ex")) ++
        Enum.filter(Path.wildcard(Path.join(@root, "priv/bin/*")), &File.regular?/1)

    for path <- files,
        {line, number} <- path |> File.read!() |> String.split("\n") |> Enum.with_index(1),
        hit = classify(line),
        hit != nil,
        do: {Path.relative_to(path, @root), number, hit, line}
  end

  defp classify(line) do
    cond do
      line =~ ~r/ex[_-]sandbox/i -> :package
      line =~ ~r/gateway/i -> :gateway
      true -> nil
    end
  end

  @tag scenario: "deployment/FR-276/S2"
  test "no script or module names a package's unit, release or binary" do
    offending =
      for {file, number, hit, line} <- hits(),
          hit == :package or not Map.has_key?(@gateway_allowed, file),
          do: "#{file}:#{number}: #{String.trim(line)}"

    assert offending == [], """
    the host toolkit names another package; declare it in that package's roles manifest:
    #{Enum.join(offending, "\n")}
    """
  end

  test "each allow-list row still has a hit" do
    hit_files = for {file, _, :gateway, _} <- hits(), uniq: true, do: file
    assert Map.keys(@gateway_allowed) -- hit_files == []
  end
end
