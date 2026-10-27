defmodule LagrangeWeb.ConfirmationController do
  @moduledoc """
  Where the mailed confirmation link lands.

  ## Why not the library's `confirm_route`

  `confirmation :confirm_new_user` is declared `require_interaction? true`, and
  the library honours that with a card holding one "Confirm your email" button.
  The button is a step nobody should have to take: they clicked the link, that
  was the interaction.

  ## Why still a POST

  ⚠️ `require_interaction?` stays on: link scanners fetch every mailed URL,
  and a GET that confirmed would spend the token in the scanner.

  So the page carries the button's POST and submits it itself on load
  (`form[data-auto-submit]`); a fetcher running no script confirms nothing.
  The button stays only inside `<noscript>`.
  """
  @moduledoc tier: :extension
  use LagrangeWeb, :controller

  def show(conn, %{"token" => token}) do
    conn
    |> put_resp_header("referrer-policy", "no-referrer")
    |> put_resp_header("cache-control", "no-store")
    |> render(:show, token: token)
  end
end
