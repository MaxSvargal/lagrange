defmodule Lagrange.Engine.RunEvent.Validations.DeclaredKind do
  @moduledoc """
  Refuses an event, or a read by kind, whose kind is not one of
  `Lagrange.Engine.RunEvent.kinds/0`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def supports(_opts), do: [Ash.Changeset, Ash.Query]

  @impl true
  def validate(%Ash.Query{} = query, _opts, _context),
    do: declared(Ash.Query.get_argument(query, :kind), :kind)

  def validate(changeset, _opts, _context),
    do: declared(Ash.Changeset.get_attribute(changeset, :kind), :kind)

  defp declared(nil, _field), do: :ok

  defp declared(kind, field) do
    if kind in Lagrange.Engine.RunEvent.kinds(),
      do: :ok,
      else: {:error, field: field, message: "is not a declared event kind", value: kind}
  end
end
