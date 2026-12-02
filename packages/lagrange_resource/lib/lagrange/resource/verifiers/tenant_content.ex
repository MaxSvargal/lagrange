defmodule Lagrange.Resource.Verifiers.TenantContent do
  @moduledoc """
  Holds a `tenant_content` declaration to the resource it sits on, at compile
  time (`tenancy/FR-016`).

  It fails the build when:

    * the `key` is not an attribute of the resource itself (a calculation, an
      aggregate or a relationship's column on another resource does not count);
    * the key attribute allows nil and the declaration gives no `unowned_rows`
      reason;
    * `from` or `removed_with` does not name a `belongs_to`;
    * `removed_with` sits beside `kept`;
    * `kept`, `unowned_rows` or `export_reason` is blank;
    * `export false` gives no `export_reason` (`tenancy/FR-033`);
    * `offboarding :product` gives no `offboarding_reason`, or sits beside
      `kept`, `removed_with`, `export false` or `export_reason`
      (`tenancy/FR-035`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    case Lagrange.Resource.Info.tenant_content_key(dsl) do
      {:ok, key} -> check(dsl, key)
      :error -> :ok
    end
  end

  defp check(dsl, key) do
    with :ok <- key_is_attribute(dsl, key),
         :ok <- key_not_null(dsl, key),
         :ok <- belongs_to(dsl, :from),
         :ok <- belongs_to(dsl, :removed_with),
         :ok <- not_removed_and_kept(dsl),
         :ok <- export_explained(dsl),
         :ok <- product_offboarding(dsl) do
      not_blank(dsl)
    end
  end

  defp key_is_attribute(dsl, key) do
    if Ash.Resource.Info.attribute(dsl, key),
      do: :ok,
      else: error(dsl, :key, "`#{inspect(key)}` is not an attribute of this resource")
  end

  defp key_not_null(dsl, key) do
    attribute = Ash.Resource.Info.attribute(dsl, key)

    if attribute.allow_nil? and unowned_rows(dsl) == :error,
      do:
        error(
          dsl,
          :key,
          "`#{inspect(key)}` allows nil; make it required, or say which rows hold no " <>
            "organization with `unowned_rows`"
        ),
      else: :ok
  end

  defp belongs_to(dsl, option) do
    case option_value(dsl, option) do
      :error ->
        :ok

      {:ok, name} ->
        case Ash.Resource.Info.relationship(dsl, name) do
          %{type: :belongs_to} -> :ok
          _other -> error(dsl, option, "`#{inspect(name)}` is not a belongs_to of this resource")
        end
    end
  end

  defp not_removed_and_kept(dsl) do
    if option_value(dsl, :removed_with) != :error and option_value(dsl, :kept) != :error,
      do: error(dsl, :removed_with, "a kept resource is not removed with a parent"),
      else: :ok
  end

  defp export_explained(dsl) do
    if option_value(dsl, :export) == {:ok, false} and option_value(dsl, :export_reason) == :error,
      do: error(dsl, :export, "`export false` needs an `export_reason`"),
      else: :ok
  end

  defp product_offboarding(dsl) do
    if option_value(dsl, :offboarding) == {:ok, :product} do
      with :ok <- offboarding_explained(dsl), do: offboarding_alone(dsl)
    else
      :ok
    end
  end

  defp offboarding_explained(dsl) do
    if option_value(dsl, :offboarding_reason) == :error,
      do: error(dsl, :offboarding, "`offboarding :product` needs an `offboarding_reason`"),
      else: :ok
  end

  defp offboarding_alone(dsl) do
    beside =
      Enum.filter([:kept, :removed_with, :export, :export_reason], fn
        :export -> option_value(dsl, :export) == {:ok, false}
        option -> option_value(dsl, option) != :error
      end)

    case beside do
      [] ->
        :ok

      options ->
        error(
          dsl,
          :offboarding,
          "`offboarding :product` may not sit beside " <>
            Enum.map_join(options, ", ", &"`#{&1}`") <>
            "; the product offboards these rows, not the platform"
        )
    end
  end

  defp not_blank(dsl) do
    [:kept, :unowned_rows, :export_reason, :offboarding_reason]
    |> Enum.find_value(:ok, fn option ->
      with {:ok, reason} <- option_value(dsl, option),
           true <- String.trim(reason) == "" do
        error(dsl, option, "the reason may not be blank")
      else
        _ -> nil
      end
    end)
  end

  defp unowned_rows(dsl), do: option_value(dsl, :unowned_rows)

  defp option_value(dsl, option) do
    case Verifier.get_option(dsl, [:tenant_content], option) do
      nil -> :error
      value -> {:ok, value}
    end
  end

  defp error(dsl, option, message) do
    {:error,
     DslError.exception(
       module: Verifier.get_persisted(dsl, :module),
       path: [:tenant_content, option],
       message: "#{inspect(Verifier.get_persisted(dsl, :module))}: #{message}"
     )}
  end
end
