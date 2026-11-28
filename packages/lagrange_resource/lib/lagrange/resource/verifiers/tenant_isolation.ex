defmodule Lagrange.Resource.Verifiers.TenantIsolation do
  @moduledoc """
  Holds a resource to what it declared about the tenant, at compile time.

  | Declaration | Outcome |
  |---|---|
  | `isolated?(true)`, recognised restriction present | compiles |
  | `isolated?(true)`, nothing about the tenant in the policies | **fails** |
  | `isolated?(true)`, a tenant comparison this cannot read or does not recognise | compiles, and is NAMED |
  | `isolated?(false)` with a non-blank `reason` | compiles |
  | `isolated?(false)` with a blank or absent `reason` | **fails** |
  | `isolated?(:by_check)` with a non-blank `reason` | compiles, not graded |
  | `isolated?(:by_check)` with a blank or absent `reason` | **fails** |
  | nothing declared, resource carries a `tenant_id` or `owner_ref` | **fails** |
  | nothing declared, no tenant identifier | compiles |

  There is no default. The third row is named by
  `Lagrange.Resource.TenantIsolation.describe/1` through `Logger.warning/1`,
  not `IO.warn/1`, which fails under `--warnings-as-errors`; the platform's
  tenant isolation listing test lists those resources. `:by_check` is for
  isolation in a check module or on the row's own id, which cannot be read
  here; the listing test names those under their own heading.

  ⚠️ **This verifier only sees resources that adopt `Lagrange.Resource`**; Spark
  cannot check a module that did not opt in, so a separate sweep grades adoption.
  """
  @moduledoc tier: :extension
  use Spark.Dsl.Verifier

  require Logger

  alias Lagrange.Resource.TenantIsolation
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @tenant_attributes [:tenant_id, :owner_ref]

  @impl true
  def verify(dsl) do
    verify_declaration(dsl, Lagrange.Resource.Info.tenant_isolation_isolated?(dsl))
  end

  defp verify_declaration(dsl, true) do
    case TenantIsolation.classify(dsl) do
      {:recognised, _findings} ->
        :ok

      :none ->
        error(
          dsl,
          :isolated?,
          """
          this resource declares `isolated?(true)` and carries nothing that restricts \
          rows to a tenant.

          The recognised form is a policy comparing the tenant identifier -- its own, or \
          one reached through a relationship -- to the caller's scope:

              policies do
                policy action_type(:read) do
                  authorize_if expr(tenant_id == ^context(:tenant_id))
                end
              end

          If this resource genuinely is not tenant-isolated, say so and say why:

              tenant_isolation do
                isolated?(false)
                reason("...")
              end
          """
        )

      _named ->
        Logger.warning(TenantIsolation.describe(dsl))
        :ok
    end
  end

  defp verify_declaration(dsl, declared) when declared in [false, :by_check] do
    case Lagrange.Resource.Info.tenant_isolation_reason(dsl) do
      {:ok, reason} when is_binary(reason) ->
        if String.trim(reason) == "" do
          blank_reason_error(dsl, declared)
        else
          :ok
        end

      _absent ->
        blank_reason_error(dsl, declared)
    end
  end

  defp verify_declaration(dsl, nil) do
    if attribute = tenant_attribute(dsl) do
      error(
        dsl,
        :isolated?,
        """
        this resource has a `#{attribute}` and does not say whether its rows \
        belong to one tenant.

        A resource that forgot to filter on the tenant and a resource that decided not to \
        are indistinguishable without this, which is the defect the section exists to \
        remove. Declare one of:

            tenant_isolation do
              isolated?(true)
            end

            tenant_isolation do
              isolated?(false)
              reason("why this one is not scoped by a tenant")
            end
        """
      )
    else
      :ok
    end
  end

  defp blank_reason_error(dsl, :by_check) do
    error(
      dsl,
      :reason,
      """
      `isolated?(:by_check)` needs a `reason`, and it may not be blank.

      `:by_check` is isolation this extension cannot grade, so the reason is the \
      only record of where it lives: name the check module or the comparison that \
      isolates the rows.
      """
    )
  end

  defp blank_reason_error(dsl, false) do
    error(
      dsl,
      :reason,
      """
      `isolated?(false)` needs a `reason`, and it may not be blank.

      The resources that are correctly not tenant-isolated are not isolated for \
      several different reasons -- one IS the tenant row, another is scoped by the user \
      who owns it. A declaration with no reason records that someone typed a keyword, not \
      that someone decided.
      """
    )
  end

  defp tenant_attribute(dsl) do
    dsl
    |> Ash.Resource.Info.attributes()
    |> Enum.find_value(&(&1.name in @tenant_attributes and &1.name))
  end

  defp error(dsl, option, message) do
    {:error,
     DslError.exception(
       module: Verifier.get_persisted(dsl, :module),
       path: [:tenant_isolation, option],
       message: message
     )}
  end
end
