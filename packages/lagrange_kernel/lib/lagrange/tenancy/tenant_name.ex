defmodule Lagrange.Tenancy.TenantName do
  @moduledoc """
  What an organization's name may be. Used by `Lagrange.Tenancy.Tenant` to block
  storing a bad name and by `Lagrange.Accounts.OrganizationCreation` to explain it.

    * Required: whitespace alone is not a name.
    * At most `max_length/0` characters, a display bound.
    * No control, format or line/paragraph separator characters (`Cc`, `Cf`,
      `Zl`, `Zp`).
    * Valid UTF-8, checked first: `String.match?/2` with `u` raises on invalid
      bytes.

  Confusables and Unicode normalisation are not handled: lossy, and the
  product owner's call.
  """
  @moduledoc tier: :public

  @typedoc "Why a name was refused. The vocabulary is shared with `Lagrange.Accounts.OrganizationCreation.Refused`."
  @type refusal :: :name_required | :name_too_long | :name_invalid_characters

  @doc """
  The longest organization name this system will store. The number is the
  product owner's; the bound itself is not optional.
  """
  @max_length 120
  @spec max_length() :: pos_integer()
  def max_length, do: @max_length

  # Unicode categories, not a blacklist that grows by incident.
  @forbidden ~r/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u

  @doc """
  Checks a submitted name, returning the form that would be stored.

  Returns `{:ok, trimmed}` or `{:error, reason}`. Surrounding whitespace is
  trimmed rather than refused, and the trimmed form is what callers store.
  """
  @spec validate(term()) :: {:ok, String.t()} | {:error, refusal()}
  def validate(name) when is_binary(name) do
    # Must stay first: the checks below assume UTF-8 and one raises.
    if String.valid?(name) do
      validate_utf8(String.trim(name))
    else
      {:error, :name_invalid_characters}
    end
  end

  # A missing or non-string name means the form was submitted empty.
  def validate(_name), do: {:error, :name_required}

  defp validate_utf8(""), do: {:error, :name_required}

  defp validate_utf8(name) do
    cond do
      String.length(name) > @max_length -> {:error, :name_too_long}
      String.match?(name, @forbidden) -> {:error, :name_invalid_characters}
      true -> {:ok, name}
    end
  end

  @doc """
  The resource's changeset error text for a refusal. Person-facing sentences
  live in the web layer.
  """
  @spec message(refusal()) :: String.t()
  def message(:name_required), do: "is required"
  def message(:name_too_long), do: "must be at most #{@max_length} characters"

  def message(:name_invalid_characters),
    do: "must not contain control, formatting or separator characters"
end
