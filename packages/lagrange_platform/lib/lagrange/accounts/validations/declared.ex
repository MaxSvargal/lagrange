defmodule Lagrange.Accounts.Validations.Declared do
  @moduledoc """
  Refuses a write whose `field` holds a value the release's product does not
  declare (`platform/FR-035/S3`). `among: :subjects` checks notification
  subjects, `among: :channels` their channels (`accounts/FR-041`), `among:
  :kinds` guidance kinds. A stored value is never checked,
  so a row the product stopped declaring still reads.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Product.Declaration

  @impl true
  def init(opts) do
    if is_atom(opts[:field]) and opts[:among] in [:subjects, :channels, :kinds],
      do: {:ok, opts},
      else: {:error, "expects field: atom and among: :subjects, :channels or :kinds"}
  end

  @impl true
  def validate(changeset, opts, _context) do
    field = Keyword.fetch!(opts, :field)

    case Ash.Changeset.get_attribute(changeset, field) do
      nil -> :ok
      value -> check(value, field, declared(opts[:among]))
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp check(value, field, declared) do
    if value in declared,
      do: :ok,
      else: {:error, field: field, message: "is not declared by this product", value: value}
  end

  defp declared(:subjects), do: Declaration.subject_names()
  defp declared(:channels), do: Declaration.channel_names()
  defp declared(:kinds), do: Declaration.kinds()
end
