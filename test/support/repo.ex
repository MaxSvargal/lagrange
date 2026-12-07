defmodule VisitorSignIn.Test.Repo do
  @moduledoc "The test database's repo, for `VisitorSignIn.Store.Ecto` when `DATABASE_URL` is set."
  use Ecto.Repo, otp_app: :visitor_sign_in, adapter: Ecto.Adapters.Postgres
end
