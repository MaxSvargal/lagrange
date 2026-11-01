defmodule MyApp.Accounts.Notices do
  @moduledoc "Mail a person is sent about their account, when the application has a mailer."

  @mailer MyApp.Mailer

  @doc "Tells `user` the owner set their password: `:sent`, or `:not_sent` without a mailer."
  def password_set(user) do
    if Code.ensure_loaded?(@mailer) and Code.ensure_loaded?(Swoosh.Email) do
      email =
        apply(Swoosh.Email, :new, [
          [
            to: to_string(user.email),
            from: Application.get_env(:my_app, :mail_from, "no-reply@localhost"),
            subject: "Your password was changed",
            text_body:
              "The owner set a new password for your account. Ask them for it, then sign in."
          ]
        ])

      case apply(@mailer, :deliver, [email]) do
        {:ok, _receipt} -> :sent
        {:error, _reason} -> :not_sent
      end
    else
      :not_sent
    end
  end
end
