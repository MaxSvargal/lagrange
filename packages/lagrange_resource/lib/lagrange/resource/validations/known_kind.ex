defmodule Lagrange.Resource.Validations.KnownKind do
  @moduledoc """
  Refuses a reference kind the registry does not list, with the error on the
  kind's attribute (`tenancy/FR-038`). Added by
  `Lagrange.Resource.Transformers.RecordReference`; it runs on a create and
  on an update that changes the kind.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def init(opts) do
    if is_atom(opts[:attribute]) and is_atom(opts[:registry]),
      do: {:ok, opts},
      else: {:error, "KnownKind needs `attribute:` and `registry:`"}
  end

  @impl true
  def validate(changeset, opts, _context) do
    attribute = opts[:attribute]

    if changeset.action_type == :create or Ash.Changeset.changing_attribute?(changeset, attribute),
      do: check(Ash.Changeset.get_attribute(changeset, attribute), opts),
      else: :ok
  end

  @impl true
  def atomic(changeset, opts, context) do
    case Keyword.fetch(changeset.atomics, opts[:attribute]) do
      {:ok, value} when is_binary(value) -> check(value, opts)
      _other -> validate(changeset, opts, context)
    end
  end

  defp check(nil, _opts), do: :ok

  defp check(kind, opts) do
    if kind in opts[:registry].kinds(),
      do: :ok,
      else:
        {:error,
         field: opts[:attribute],
         message: "%{kind} is not a kind the registry knows",
         vars: [kind: kind]}
  end
end
