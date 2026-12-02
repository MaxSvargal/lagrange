defmodule LagrangeAdminWeb.OperatorFixtures do
  @moduledoc """
  `LagrangeAdminWeb.OperatorEnrollment`'s operator, and a connection signed in
  as one.
  """
  use Boundary, top_level?: true, deps: [LagrangeAdminWeb, LagrangeAdminWeb.OperatorEnrollment]

  import Phoenix.ConnTest, only: [dispatch: 5, recycle: 1]

  alias LagrangeAdminWeb.OperatorEnrollment

  defdelegate password, to: OperatorEnrollment
  defdelegate enrolled_operator, to: OperatorEnrollment
  defdelegate enrolled_operator(email), to: OperatorEnrollment
  defdelegate secret_for(email), to: OperatorEnrollment
  defdelegate code(email), to: OperatorEnrollment
  defdelegate code(email, offset), to: OperatorEnrollment

  @doc "A connection signed in as `operator` through the sign-in form's route."
  def sign_in(conn, operator, offset \\ 0) do
    conn
    |> dispatch(LagrangeAdminWeb.endpoint(), :post, "/auth/operator/password/sign_in", %{
      "operator" => %{
        "email" => to_string(operator.email),
        "password" => OperatorEnrollment.password(),
        "totp_code" => OperatorEnrollment.code(operator.email, offset)
      }
    })
    |> recycle()
  end
end
