defmodule Lagrange.Loop.Steward.Pause do
  @moduledoc """
  The steward's kill switch (`coding-loop/FR-367`, design D6): the hold
  `steward`, set by `mix lagrange.loop pause --steward` and lifted by
  `resume --steward`. The runner reads it before every action, and the
  status lists it with who set it, as it lists every hold. The hold carries
  the repository's name (`coding-loop/FR-516`), so a pause typed in any
  checkout of the repository holds a pass run from any other, and
  `{:repo, name}` in place of a root acts on the repository of that name
  (`coding-loop/FR-622`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.Hold

  @target "steward"

  @type target :: Path.t() | {:repo, String.t()}

  @doc "Sets the hold `steward` for the repository of `root` for `by`, the person or the orchestrator."
  @spec pause(target(), String.t(), String.t()) :: :ok
  def pause(root, by, reason) do
    Ash.create!(
      Hold,
      %{
        repo: name(root),
        target: @target,
        reason: reason,
        by: by,
        lifts: "resume --steward"
      },
      action: :place
    )

    :ok
  end

  @doc "Lifts the hold `steward` of the repository of `root` for `by`; `{:ok, holds lifted}`."
  @spec resume(target(), String.t()) :: {:ok, non_neg_integer()}
  def resume(root, by) do
    holds = active(root)
    Enum.each(holds, &Ash.update!(&1, %{lifted_by: by}, action: :lift))
    {:ok, length(holds)}
  end

  @doc "Why the steward is paused in the repository of `root`, or nil."
  @spec held(target()) :: String.t() | nil
  def held(root) do
    Enum.find_value(active(root), fn hold ->
      "the steward is paused by #{hold.by}: #{hold.reason}; " <>
        "lift it with mix lagrange.loop resume --steward"
    end)
  end

  defp name({:repo, name}), do: name
  defp name(root), do: Repository.name(root)

  # A hold of both columns null stops every repository, as before.
  defp active(root) do
    name = name(root)

    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(
      target == @target and (repo == ^name or (is_nil(repo) and is_nil(repo_root)))
    )
    |> Ash.read!()
  end
end
