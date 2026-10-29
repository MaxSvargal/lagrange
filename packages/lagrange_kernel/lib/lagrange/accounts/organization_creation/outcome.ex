defmodule Lagrange.Accounts.OrganizationCreation.Outcome do
  @moduledoc """
  The one way out of the organization creation path: every exit emits exactly
  one terminal event, including a raise, an exit and a timeout. The creation
  path returns one of these terms, and this module alone turns it into an
  event and a public return value:

      {:ok, %{founded?: true} = result}    -> [..., :organization, :created]
      {:ok, %{founded?: false} = result}   -> [..., :organization, :existing]
      {:refused, reason, name}             -> [..., :organization, :refused]
      {:failed, stage, error, tenant}      -> [..., :organization, :failed]

  `settle/3` wraps the whole path, so every way a function stops is covered:

    * **It returns one of the terms.** Classified and emitted here.
    * **It returns something else.** `terminal/2` raises, the `rescue` emits
      `:failed` naming the term, and the exception surfaces.
    * **It raises.** Rescued, emitted and re-raised with the original stacktrace.
    * **It exits or throws.** Caught, emitted and re-exited or re-thrown
      unchanged; a `{:timeout, _}` exit is its own stage.

  Never swallow an exception here: as an `{:error, _}` it would look like a
  refusal. Each `terminal/2` clause builds its return value before emitting, so
  one call never emits twice.

  On an exceptional exit only, `settle/3` calls its `wreckage` lookup so the
  `:failed` event names the row a crash may have left. The lookup answers `nil`
  on failure, so the original crash is not replaced.
  """
  @moduledoc tier: :internal

  alias Lagrange.Accounts.OrganizationCreation.Refused
  alias Lagrange.Accounts.Telemetry
  alias Lagrange.Tenancy.Tenant

  @typedoc """
  What the creation path returns instead of emitting.

  Not a public vocabulary: the contract between
  `Lagrange.Accounts.OrganizationCreation` and this module.
  """
  @type t ::
          {:ok,
           %{
             required(:founded?) => boolean(),
             required(:tenant) => Tenant.t(),
             optional(any()) => any()
           }}
          | {:refused, atom(), String.t() | nil}
          | {:failed, atom(), term(), Tenant.t() | nil}

  @doc """
  Runs `fun` and turns however it ends into exactly one terminal event.

  `wreckage` is a zero-arity lookup for the row a crashed attempt may have left
  behind; it is called only when `fun` raises, exits or throws.

  Returns `{:ok, result}` or `{:error, error}` for a normal return. Re-raises,
  re-exits and re-throws everything else after emitting for it.
  """
  @spec settle(term(), (-> Tenant.t() | nil), (-> t())) :: {:ok, map()} | {:error, term()}
  def settle(user_id, wreckage, fun) when is_function(wreckage, 0) and is_function(fun, 0) do
    try do
      terminal(fun.(), user_id)
    rescue
      exception ->
        terminal({:failed, :raised, exception, wreckage_or_nil(wreckage)}, user_id)
        reraise exception, __STACKTRACE__
    catch
      :exit, reason ->
        terminal({:failed, exit_stage(reason), reason, wreckage_or_nil(wreckage)}, user_id)
        exit(reason)

      :throw, value ->
        terminal({:failed, :thrown, value, wreckage_or_nil(wreckage)}, user_id)
        throw(value)
    end
  end

  # `:created` counts organizations that came into existence; `:existing`
  # counts double submits and repaired crashes. `founded?` is `true` only when
  # this call's own provision inserted the row.
  defp terminal({:ok, %{founded?: true, tenant: tenant} = result}, user_id) do
    Telemetry.organization_created(user_id, tenant.id)
    {:ok, result}
  end

  defp terminal({:ok, %{founded?: false, tenant: tenant} = result}, user_id) do
    Telemetry.organization_existing(user_id, tenant.id)
    {:ok, result}
  end

  defp terminal({:refused, reason, name}, user_id) when is_atom(reason) do
    # Built before the emit, so a failure in here cannot produce two events.
    error = Ash.Error.to_error_class(Refused.exception(reason: reason, name: name))
    Telemetry.organization_creation_refused(user_id, reason)
    {:error, error}
  end

  # Not a refusal: the caller cannot fix it. Its own event separates
  # infrastructure failure from "no". The error is returned unwrapped, so
  # `Lagrange.Accounts.OrganizationCreation.refusal/1` answers `nil` for it.
  defp terminal({:failed, stage, error, tenant}, user_id) when is_atom(stage) do
    Telemetry.organization_creation_failed(user_id, stage, tenant)
    {:error, error}
  end

  # Closes the set: an unknown term raises here, and `settle/3`'s `rescue`
  # turns that into one `:failed` event naming it, then re-raises.
  defp terminal(other, _user_id) do
    raise ArgumentError,
          """
          the organization creation path returned a term with no terminal event:

              #{inspect(other)}

          Every exit must return one of `{:ok, result}`, `{:refused, reason, name}`
          or `{:failed, stage, error, tenant}` (017 `FR-052`, amended a fourth
          time). Add the new outcome to the vocabulary rather than returning
          past it.
          """
  end

  # A timed-out exit is its own stage: whatever timed out may still be running.
  defp exit_stage({:timeout, _call}), do: :timed_out
  defp exit_stage(:timeout), do: :timed_out
  defp exit_stage(_reason), do: :exited

  defp wreckage_or_nil(wreckage) do
    wreckage.()
  rescue
    _exception -> nil
  catch
    _kind, _reason -> nil
  end
end
