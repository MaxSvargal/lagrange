defmodule Lagrange.Resource.Secrets.Reveal do
  @moduledoc """
  The one read path of a declared secret (`platform/FR-281`), behind the
  `Lagrange.Resource.Secrets.reveal/2` macro that names the caller.
  """
  @moduledoc tier: :internal

  alias Lagrange.Resource.Secrets
  alias Lagrange.Resource.Secrets.{Encrypted, Error, Sealed}

  @event [:lagrange, :secret, :reveal]

  @doc false
  # The events this module emits, read by the `telemetry_declared` gate.
  @spec events() :: [[atom()]]
  def events, do: [@event]

  @doc false
  @spec reveal(Ash.Resource.record(), atom(), module() | nil) ::
          {:ok, String.t() | map() | nil} | {:error, Error.t()}
  def reveal(%resource{} = record, field, caller) when is_atom(field) do
    unless field in Secrets.declared(resource) do
      raise ArgumentError,
            "#{inspect(resource)} declares no secret #{inspect(field)}; " <>
              "declared: #{inspect(Secrets.declared(resource))}"
    end

    result =
      case loaded(record, field) do
        nil -> {:ok, nil}
        %Sealed{} = sealed -> Encrypted.open(sealed)
      end

    :telemetry.execute(@event, %{count: 1}, %{
      resource: resource,
      field: field,
      id: Map.get(record, :id),
      caller: caller,
      result: elem(result, 0)
    })

    result
  end

  @doc false
  @spec reveal!(Ash.Resource.record(), atom(), module() | nil) :: String.t() | map() | nil
  def reveal!(record, field, caller) do
    case reveal(record, field, caller) do
      {:ok, value} -> value
      {:error, error} -> raise error
    end
  end

  defp loaded(record, field) do
    case Map.get(record, field) do
      %Ash.NotLoaded{} -> record |> Ash.load!(field, authorize?: false) |> Map.get(field)
      value -> value
    end
  end
end
