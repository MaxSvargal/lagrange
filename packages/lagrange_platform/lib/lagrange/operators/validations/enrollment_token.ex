defmodule Lagrange.Operators.Validations.EnrollmentToken do
  @moduledoc """
  Accepts `:enroll`'s token only when it is this operator's enrollment token,
  signed, unrevoked and still stored as unexpired.

  The stored row is checked as well as the signature: the row's `expires_at`
  is the lifetime the platform issued, and revoking the row is how the token is
  spent.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias AshAuthentication.Jwt
  alias AshAuthentication.TokenResource
  alias Lagrange.Operators.Token

  @impl true
  def validate(changeset, _opts, _context) do
    operator = changeset.data
    token = Ash.Changeset.get_argument(changeset, :token)

    with true <- is_binary(token),
         {:ok, %{"act" => "enroll", "sub" => sub, "jti" => jti}, _resource} <-
           Jwt.verify(token, operator.__struct__),
         true <- sub == AshAuthentication.user_to_subject(operator),
         {:ok, [_stored]} <-
           TokenResource.Actions.get_token(Token, %{"jti" => jti, "purpose" => "enrollment"},
             authorize?: false
           ) do
      :ok
    else
      _refused -> {:error, field: :token, message: "is invalid or expired"}
    end
  end
end
