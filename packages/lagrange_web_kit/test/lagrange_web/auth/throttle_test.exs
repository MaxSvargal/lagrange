defmodule LagrangeWeb.Auth.ThrottleTest do
  @moduledoc "Repeated sign-in and reset attempts are held back for a while (`accounts/FR-049`)."
  # Sync: named_process -- the throttle's counter is one named table.
  use Lagrange.Platform.DataCase, async: false
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import Phoenix.ConnTest
  import Plug.Conn, only: [get_resp_header: 2, get_session: 1, put_private: 3, put_req_header: 3]
  import Plug.Test, only: [init_test_session: 2]

  alias Lagrange.Accounts.PasswordReset
  alias LagrangeWeb.Auth.Throttle
  alias LagrangeWeb.Auth.Throttle.Source

  @endpoint LagrangeWebKit.TestEndpoint

  defp address, do: "person-#{System.unique_integer([:positive])}@example.com"

  defp client(n), do: %Source{client: "198.51.100.#{n}"}

  defp remembered_browser(address) do
    session =
      build_conn()
      |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
      |> init_test_session(%{})
      |> Throttle.admitted(address)
      |> get_session()

    Throttle.source(%{address: {192, 0, 2, 7}}, [], session)
  end

  defp reset_jobs(address) do
    [worker: PasswordReset]
    |> all_enqueued()
    |> Enum.filter(&(&1.args["email"] == address))
  end

  @tag scenario: "accounts/FR-049/S1"
  test "the sixth sign-in a minute from one client is held back" do
    address = address()

    for _attempt <- 1..5, do: assert(Throttle.sign_in(address, client(1)) == :ok)

    assert {:limited, seconds} = Throttle.sign_in(address, client(1))
    assert seconds <= 60
    assert Throttle.sign_in(address, client(2)) == :ok
  end

  @tag scenario: "accounts/FR-049/S2"
  test "a reset request posted directly is held back as the form's is" do
    address = address()

    post_reset = fn ->
      build_conn(:post, "/reset", %{"user" => %{"email" => address}})
      |> init_test_session(%{})
      |> put_private(:plug_skip_csrf_protection, true)
      |> put_private(:phoenix_endpoint, @endpoint)
      |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
      |> LagrangeWeb.Test.Router.call(LagrangeWeb.Test.Router.init([]))
    end

    first = post_reset.()
    assert get_resp_header(first, "retry-after") == []
    assert [_job] = reset_jobs(address)

    second = post_reset.()
    assert [wait] = get_resp_header(second, "retry-after")
    assert String.to_integer(wait) in 1..60
    assert [_job] = reset_jobs(address)
  end

  @tag scenario: "accounts/FR-049/S3"
  test "the owner's browser is tried after fifty strangers" do
    address = address()
    browser = remembered_browser(address)

    for n <- 1..50, do: Throttle.sign_in(address, %Source{client: "203.0.113.#{n}"})
    assert {:limited, _seconds} = Throttle.sign_in(address, %Source{client: "203.0.113.51"})

    assert Throttle.sign_in(address, browser) == :ok
  end

  @tag scenario: "accounts/FR-049/S4"
  test "a forwarded address is believed only from the front proxy" do
    forwarded = fn remote_ip ->
      build_conn()
      |> Map.put(:remote_ip, remote_ip)
      |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
      |> put_req_header("x-forwarded-for", "203.0.113.9")
      |> Throttle.source()
    end

    assert forwarded.({127, 0, 0, 1}).client == "203.0.113.9"
    assert forwarded.({198, 51, 100, 2}).client == "198.51.100.2"
  end
end
