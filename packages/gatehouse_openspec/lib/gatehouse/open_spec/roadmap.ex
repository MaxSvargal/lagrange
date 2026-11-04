defmodule Gatehouse.OpenSpec.Roadmap do
  @moduledoc """
  The roadmap derived from change metadata (`verification/FR-1011`).
  `planned?/3` and `maintenance?/3` say once, for every command that
  asks, whether a draft is planned and whether it is maintenance.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Metadata, Tree}

  @doc """
  Whether `change` is planned: it holds `design.md`, `tasks.md` and a
  contract (`contract.yaml`, or the `proposed_contract:` path), or its
  metadata sets `skip_specs: true` and it holds `tasks.md`; and its
  metadata does not read `plan: ready`, which asks for a plan again.
  """
  @spec planned?(Path.t(), Tree.change(), keyword()) :: boolean()
  def planned?(root, change, settings) do
    has? = &File.exists?(Path.join([root, change.dir, &1]))

    artifacts? =
      (has?.("design.md") and has?.("tasks.md") and contract?(root, change, settings)) or
        (flag?(change, "skip_specs") and has?.("tasks.md"))

    artifacts? and Metadata.text(change.metadata, "plan") != "ready"
  end

  @doc """
  Whether `change` is a maintenance draft: planned, with `skip_specs:
  true`, `origin: agent` and `blast_radius: contained`, holding a proposal
  and tasks and no `specs/` folder or contract.
  """
  @spec maintenance?(Path.t(), Tree.change(), keyword()) :: boolean()
  def maintenance?(root, change, settings) do
    has? = &File.exists?(Path.join([root, change.dir, &1]))

    planned?(root, change, settings) and flag?(change, "skip_specs") and
      Metadata.text(change.metadata, "origin") == "agent" and
      Metadata.text(change.metadata, "blast_radius") == "contained" and
      has?.("proposal.md") and has?.("tasks.md") and not has?.("specs") and
      not contract?(root, change, settings)
  end

  defp contract?(root, change, settings) do
    paths = ["contract.yaml" | List.wrap(settings[:proposed_contract])]
    Enum.any?(paths, &File.exists?(Path.join([root, change.dir, &1])))
  end

  defp flag?(change, key), do: Metadata.text(change.metadata, key) == "true"
end
