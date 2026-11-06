defmodule Lagrange.Engine.Role do
  @moduledoc """
  The pipeline roles a run moves through, as one `Ash.Type.Enum` owned by
  neither resource that uses it. Its values, labels and descriptions are the
  union of every registered pipeline's `roles` section (`agents/FR-392`,
  `agents/FR-394`): written roles, then retired roles and retired stages.
  The order carries no meaning; stage order is `Lagrange.Engine.Pipeline.stages/1`.

  A retired role is one a row recorded before it merged into another still
  carries: it reads, and nothing writes it (`written/0`).

  ## The labels are the product's words

  A label is what a person sees, so it is the word the person already knows,
  not the pipeline's identifier.
  """
  @moduledoc tier: :public
  use Lagrange.Engine.Vocabulary, read: :role_values

  @doc "The roles a stage row is written with: every value but the retired ones."
  @spec written() :: [atom()]
  def written, do: Lagrange.Engine.Pipelines.written_roles()

  @doc "The role `role` reads as: the one a retired role merged into, else itself."
  @spec current(atom()) :: atom()
  def current(role) do
    case Map.fetch(Lagrange.Engine.Pipelines.retired(), role) do
      {:ok, {reads_as, _pass}} -> reads_as
      :error -> role
    end
  end
end
