defmodule VisitorSignIn.SessionTest do
  # protects: a session cookie works on its own host only, slides 60 days, and ends everywhere at once
  use ExUnit.Case, async: true

  import Plug.Test

  alias VisitorSignIn.Session

  @day 24 * 60 * 60

  setup do
    {:ok, pid} = VisitorSignIn.Store.Memory.start_link()
    store = {VisitorSignIn.Store.Memory, pid}
    secrets = %{"a.example" => "secret-of-a", "b.example" => "secret-of-b"}

    %{
      store: store,
      opts: fn now ->
        Session.init(store: store, secret: &Map.fetch!(secrets, &1), clock: fn -> now end)
      end
    }
  end

  defp request(host, cookie, opts) do
    conn(:get, "https://#{host}/")
    |> then(&if(cookie, do: put_req_cookie(&1, "_visitor_session", cookie), else: &1))
    |> Session.call(opts)
  end

  defp signed_in(host, account, opts) do
    conn = host |> request(nil, opts) |> Session.sign_in(account)
    conn.resp_cookies["_visitor_session"].value
  end

  @tag scenario: "accounts/FR-102/S1"
  test "a cookie on another host", %{opts: opts} do
    cookie = signed_in("a.example", "acct-1", opts.(0))

    assert request("a.example", cookie, opts.(10)).assigns.visitor_account == "acct-1"
    assert request("b.example", cookie, opts.(10)).assigns.visitor_account == nil
  end

  @tag scenario: "accounts/FR-102/S2"
  test "ending all sessions", %{store: store, opts: opts} do
    phone = signed_in("a.example", "acct-1", opts.(0))
    laptop = signed_in("a.example", "acct-1", opts.(0))
    other = signed_in("a.example", "acct-2", opts.(0))

    assert :ok = Session.end_all(store, "acct-1")

    assert request("a.example", phone, opts.(10)).assigns.visitor_account == nil
    assert request("a.example", laptop, opts.(10)).assigns.visitor_account == nil
    assert request("a.example", other, opts.(10)).assigns.visitor_account == "acct-2"
  end

  test "a session slides 60 days from the last visit and its cookie is host-only", %{opts: opts} do
    cookie = signed_in("a.example", "acct-1", opts.(0))
    conn = request("a.example", cookie, opts.(59 * @day))

    assert conn.assigns.visitor_account == "acct-1"

    assert %{http_only: true, secure: true, same_site: "Lax", max_age: max_age} =
             conn.resp_cookies["_visitor_session"]

    assert max_age == 60 * @day
    refute Map.has_key?(conn.resp_cookies["_visitor_session"], :domain)

    assert request("a.example", cookie, opts.(118 * @day)).assigns.visitor_account == "acct-1"
    assert request("a.example", cookie, opts.(179 * @day)).assigns.visitor_account == nil
  end

  test "signing out ends this session only", %{opts: opts} do
    one = signed_in("a.example", "acct-1", opts.(0))
    two = signed_in("a.example", "acct-1", opts.(0))

    "a.example" |> request(one, opts.(5)) |> Session.sign_out()

    assert request("a.example", one, opts.(10)).assigns.visitor_account == nil
    assert request("a.example", two, opts.(10)).assigns.visitor_account == "acct-1"
  end
end
