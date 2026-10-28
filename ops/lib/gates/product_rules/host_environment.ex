defmodule Ops.Gates.ProductRules.HostEnvironment do
  @moduledoc """
  Every name `ops/host/axonn.env.example` documents is one the converge
  renders into `/etc/axonn/axonn.env`, so a converge never drops a value the
  operator set (`deployment/FR-074`).
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @example "ops/host/axonn.env.example"
  @renders [
    "ops/ansible/templates/axonn.env.j2",
    "ops/ansible/inventory/group_vars/all/product.yml",
    "packages/lagrange_host/priv/ansible/roles/platform/defaults/main.yml"
  ]

  @impl true
  def rules, do: [rule("host_environment_kept", &check/1)]

  @doc "The findings of `host_environment_kept` over `root`."
  def check(root) do
    rendered = Enum.map_join(@renders, "\n", &File.read!(Path.join(root, &1)))

    for {line, number} <-
          root |> Path.join(@example) |> File.read!() |> String.split("\n") |> Enum.with_index(1),
        [_, name] <- [Regex.run(~r/^([A-Z][A-Z0-9_]*)=/, line)],
        not (rendered =~ ~r/\b#{name}\b/) do
      %{
        file: @example,
        line: number,
        message: "#{name} is not rendered by the converge; add it to axonn_operator_settings"
      }
    end
  end
end
