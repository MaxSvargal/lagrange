defmodule Lagrange.Accounts.MailLayoutTest do
  @moduledoc """
  `Lagrange.Accounts.MailLayout`: one frame for every product mail, in the mail's
  language, and that language reaching the provider through the queue.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo
  # guards: BUG-025, system mails were unstyled and mixed English into Russian

  import Swoosh.TestAssertions

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.MailLayout
  alias Lagrange.Mailer.UnisenderGo
  alias Swoosh.Email

  defp framed(locale) do
    Email.new(to: "person@example.test", from: {"Axonn", "mail@example.test"}, subject: "Title")
    |> MailLayout.put(
      locale,
      "Title <b>",
      "<p>Body&nbsp;text</p>",
      {"Open", "https://example.test/x?a=1&b=2"}
    )
  end

  @tag subject: "Lagrange.Accounts.MailLayout/draws-title-body-and-one-button"
  test "draws the title, body and one button, escaped, with a plain-text twin" do
    email = framed(:en)

    assert email.html_body =~ ~s(<html lang="en">)
    assert email.html_body =~ "Title &lt;b&gt;"
    assert email.html_body =~ "<p>Body&nbsp;text</p>"
    assert email.html_body =~ ~s(href="https://example.test/x?a=1&b=2")
    assert email.html_body =~ "If the button does not work"
    assert email.text_body =~ "Open: https://example.test/x?a=1&b=2"
    refute email.text_body =~ "<p>"
  end

  @tag subject: "Lagrange.Accounts.MailLayout/russian-mail-has-russian-frame-words"
  test "Russian mail has Russian frame words and is marked for the provider" do
    email = framed(:ru)

    assert email.html_body =~ ~s(<html lang="ru">)
    # "If the button does not open" in Russian
    assert email.html_body =~
             "\u{0415}\u{0441}\u{043B}\u{0438} \u{043A}\u{043D}\u{043E}\u{043F}\u{043A}\u{0430} \u{043D}\u{0435} \u{043E}\u{0442}\u{043A}\u{0440}\u{044B}\u{0432}\u{0430}\u{0435}\u{0442}\u{0441}\u{044F}"

    refute email.html_body =~ "If the button does not work"
    assert MailLayout.language(email) == :ru
    assert UnisenderGo.message(email)["global_language"] == "ru"
  end

  @tag subject: "Lagrange.Accounts.MailLayout/unmarked-mail-is-in-the-default-language"
  test "an unmarked mail is in the default language and sends none" do
    email =
      Email.new(to: "person@example.test", from: {"Axonn", "mail@example.test"}, subject: "Hi")

    assert MailLayout.language(email) == :en
    refute Map.has_key?(UnisenderGo.message(email), "global_language")
  end

  @tag subject: "Lagrange.Accounts.MailLayout/language-survives-the-identity-mail-queue"
  test "the language survives the identity mail queue" do
    assert {:ok, job} = framed(:ru) |> IdentityMail.deliver_later()
    assert job.args["language"] == "ru"

    assert :ok = perform_job(IdentityMail, job.args)
    assert_email_sent(fn email -> assert email.provider_options[:global_language] == "ru" end)
  end
end
