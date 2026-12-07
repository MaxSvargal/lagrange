defmodule VisitorSignIn.MailLinkTest do
  # protects: a mail link signs in once, only by its button, and sends at most 3 mails per 15 minutes
  use VisitorSignIn.ProviderCase,
    async: true,
    provider: VisitorSignIn.Providers.MailLink,
    ttl: 900

  alias VisitorSignIn.Providers.MailLink

  setup do
    {:ok, pid} = VisitorSignIn.Store.Memory.start_link()
    test = self()

    ctx = %{
      host: "a.example",
      store: {VisitorSignIn.Store.Memory, pid},
      now: 1_800_000_000,
      mailer: fn email, url -> send(test, {:mail, email, url}) end,
      link: fn token -> "https://a.example/sign-in/mail/" <> token end
    }

    %{ctx: ctx}
  end

  def answer(%{ctx: ctx}) do
    {:sent, :mail} =
      MailLink.start(
        %{"email" => "visitor-#{System.unique_integer([:positive])}@example.com"},
        ctx
      )

    assert_received {:mail, _email, "https://a.example/sign-in/mail/" <> token}
    {%{"token" => token}, ctx}
  end

  @tag scenario: "accounts/FR-098/S1"
  test "a mail scanner spends nothing", %{ctx: ctx} do
    {:sent, :mail} = MailLink.start(%{"email" => " Ann@Example.com "}, ctx)
    assert_received {:mail, "ann@example.com", "https://a.example/sign-in/mail/" <> token}

    assert {:ok, :confirm} = MailLink.page(%{"token" => token}, ctx)
    assert {:ok, :confirm} = MailLink.page(%{"token" => token}, ctx)

    assert {:ok, %{provider: :mail_link, email: "ann@example.com", email_verified?: true}} =
             MailLink.finish(%{"token" => token}, ctx)

    assert {:error, :replayed} = MailLink.page(%{"token" => token}, ctx)
  end

  @tag scenario: "accounts/FR-098/S2"
  test "a fourth request in 15 minutes", %{ctx: ctx} do
    answers =
      for minute <- 0..3,
          do: MailLink.start(%{"email" => "ann@example.com"}, %{ctx | now: ctx.now + minute * 60})

    assert answers == List.duplicate({:sent, :mail}, 4)
    assert_received {:mail, _, _}
    assert_received {:mail, _, _}
    assert_received {:mail, _, _}
    refute_received {:mail, _, _}

    assert {:sent, :mail} =
             MailLink.start(%{"email" => "ann@example.com"}, %{ctx | now: ctx.now + 18 * 60 + 1})

    assert_received {:mail, _, _}
  end
end
