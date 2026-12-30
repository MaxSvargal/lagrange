defmodule Ops.ProposalChecks do
  @moduledoc """
  The commit step over the change documents (`verification/FR-1305`): a finding
  of the citations or the forward review check refuses only in a change whose
  files the diff touches (`Gatehouse.OpenSpec.Scope.touched?/3`). `mix
  openspec.check` judges every open change.
  """

  alias Gatehouse.{Base, Check, Config, Finding}
  alias Gatehouse.OpenSpec.{Citations, ForwardReview, Scope}

  @checks [Citations, ForwardReview]

  @doc "The step's outcome over `root`; `base:` defaults to the resolved base."
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()} | {:warned, String.t()}
  def run(root \\ Config.root(), opts \\ []) do
    touched = touched(root, Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end))
    settings = Gatehouse.OpenSpec.settings(root)

    found =
      for check <- @checks,
          blocks = Check.blocking?(check),
          finding <- check.findings(root),
          touched == :unread or Scope.touched?(finding.file, touched, settings),
          do: {Finding.blocks?(finding, blocks), "  " <> Finding.describe(finding)}

    text = Enum.map_join(found, "\n", &elem(&1, 1))

    cond do
      found == [] -> :ok
      Enum.any?(found, &elem(&1, 0)) -> {:error, text}
      true -> {:warned, text}
    end
  end

  defp touched(root, base) do
    case Base.changes(root, base) do
      {:ok, changes} -> Enum.map(changes, &elem(&1, 1))
      {:error, _} -> :unread
    end
  end
end
