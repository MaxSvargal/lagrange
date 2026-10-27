defmodule LagrangeWeb.Auth.Refusal do
  @moduledoc """
  What an identity form says when it is refused: one sentence per problem,
  attached to the field it is about (`accounts/FR-025`). Shared by the front
  door's forms and `LagrangeWeb.AuthController`, so a form posted without
  JavaScript reads the same as one validated over the socket.
  """
  @moduledoc tier: :internal

  use Gettext, backend: LagrangeWeb.Gettext

  @type field :: :email | :password | :password_confirmation | :reset_token | nil

  @doc "The problems in `error`, field first, in the order they were found."
  @spec describe(term()) :: [{field(), String.t()}]
  def describe(error) do
    error
    |> leaves()
    |> without_mismatch_of_a_refused_password()
    |> Enum.map(&say/1)
    |> Enum.uniq()
    |> case do
      [] -> [{nil, incorrect()}]
      said -> said
    end
  end

  @doc "Every problem in `error` as one paragraph."
  @spec sentence(term()) :: String.t()
  def sentence(error), do: error |> describe() |> Enum.map_join(" ", &elem(&1, 1))

  @doc "Whether `error` refused an address that has not been confirmed."
  @spec unconfirmed?(term()) :: boolean()
  def unconfirmed?(%AshAuthentication.Errors.UnconfirmedUser{}), do: true

  def unconfirmed?(%_{} = error) do
    [:caused_by, :errors]
    |> Enum.flat_map(fn key -> error |> Map.get(key) |> List.wrap() end)
    |> Enum.any?(&unconfirmed?/1)
  end

  def unconfirmed?(_other), do: false

  @doc "The sign-in refusal that names neither field."
  def incorrect, do: gettext("Incorrect email or password.")

  # The confirmation is compared with the password as the action cast it, and a
  # password refused for its length is nil there, so an identical confirmation
  # reads as different. The password's own refusal is what the person can act on.
  defp without_mismatch_of_a_refused_password(leaves) do
    if Enum.any?(leaves, &match?(%{field: :password}, &1)),
      do: Enum.reject(leaves, &confirmation_mismatch?/1),
      else: leaves
  end

  defp confirmation_mismatch?(%struct{field: :password_confirmation})
       when struct not in [Ash.Error.Changes.Required, Ash.Error.Query.Required],
       do: true

  defp confirmation_mismatch?(_leaf), do: false

  defp leaves(%AshAuthentication.Errors.AuthenticationFailed{
         caused_by: %Ash.Error.Invalid{} = cause
       }),
       do: leaves(cause)

  defp leaves(%AshAuthentication.Errors.AuthenticationFailed{} = error), do: [error]

  defp leaves(%{errors: [_ | _] = errors}), do: Enum.flat_map(errors, &leaves/1)
  defp leaves(errors) when is_list(errors), do: Enum.flat_map(errors, &leaves/1)
  defp leaves(%_{} = error), do: [error]
  defp leaves(_other), do: []

  defp say(%{field: field} = error) when field in [:email, :password, :password_confirmation] do
    {field, field_message(field, error)}
  end

  defp say(%{field: :reset_token}),
    do:
      {:reset_token,
       gettext("This reset link has expired or was already used. Ask for a new one.")}

  defp say(%AshAuthentication.Errors.InvalidToken{}),
    do:
      {:reset_token,
       gettext("This reset link has expired or was already used. Ask for a new one.")}

  defp say(_error), do: {nil, incorrect()}

  defp field_message(field, %struct{})
       when struct in [Ash.Error.Changes.Required, Ash.Error.Query.Required],
       do: required(field)

  defp field_message(:email, %{private_vars: [_ | _] = vars} = error) do
    if Keyword.get(vars, :constraint_type) == :unique,
      do: gettext("An account with this email already exists. Sign in instead."),
      else: email_message(error)
  end

  defp field_message(:email, error), do: email_message(error)

  defp field_message(:password, %{vars: vars} = error) when is_list(vars) do
    case Keyword.get(vars, :min) do
      nil -> gettext("Password %{problem}", problem: raw(error))
      min -> gettext("The password must be at least %{min} characters long.", min: min)
    end
  end

  defp field_message(:password, error), do: gettext("Password %{problem}", problem: raw(error))

  defp field_message(:password_confirmation, _error), do: gettext("The passwords do not match.")

  defp email_message(error) do
    case raw(error) do
      "is not an email address" <> _ ->
        gettext("This is not an email address. Check it for a typo, like a missing @.")

      message ->
        gettext("Email %{problem}", problem: message)
    end
  end

  defp required(:email), do: gettext("Enter your email address.")
  defp required(:password), do: gettext("Enter a password.")
  defp required(:password_confirmation), do: gettext("Repeat the password.")

  defp raw(%{message: message, vars: vars}) when is_binary(message) do
    Enum.reduce(List.wrap(vars), message, fn
      {key, value}, acc when is_binary(value) or is_number(value) or is_atom(value) ->
        String.replace(acc, "%{#{key}}", to_string(value))

      _var, acc ->
        acc
    end)
  end

  defp raw(%{message: message}) when is_binary(message), do: message
  defp raw(error) when is_exception(error), do: Exception.message(error)
  defp raw(_error), do: "is not valid"
end
