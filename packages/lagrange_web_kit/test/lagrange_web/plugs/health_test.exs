defmodule LagrangeWeb.Plugs.HealthTest do
  @moduledoc "`GET /health` answers for the repo and names the part that failed (`platform/FR-094`)."
  # Sync: :lagrange_kernel repo -- the plug reads the configured repo, which each test replaces
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Conn
  import Plug.Test

  alias LagrangeWeb.Plugs.Health

  defmodule Answering do
    @moduledoc false
    def query("SELECT 1", [], timeout: 2_000), do: {:ok, %{rows: [[1]]}}
  end

  defmodule Down do
    @moduledoc false
    def query(_sql, _params, _opts), do: {:error, :econnrefused}
  end

  defmodule Hanging do
    @moduledoc false
    def query(_sql, _params, _opts) do
      receive do
        :never -> {:ok, %{}}
      end
    end
  end

  defmodule Raising do
    @moduledoc false
    def query(_sql, _params, _opts), do: raise("secret host db.internal")
  end

  defp health(method \\ :get, path \\ "/health"),
    do: conn(method, path) |> Health.call(Health.init([]))

  test "a healthy repo answers 200 ok, for GET and HEAD" do
    with_config(:lagrange_kernel, repo: Answering)

    assert %{status: 200, resp_body: "ok", halted: true} = conn = health()
    assert get_resp_header(conn, "cache-control") == ["no-store"]
    assert %{status: 200, halted: true} = health(:head)
  end

  @tag scenario: "platform/FR-094/S1"
  test "a repo that is down answers unhealthy and names the failing part" do
    with_config(:lagrange_kernel, repo: Down)

    assert %{status: 503, resp_body: "unavailable: repo", halted: true} = health()
  end

  test "a repo that hangs fails within the timeout" do
    with_config(:lagrange_kernel, repo: Hanging)

    {micros, conn} = :timer.tc(fn -> health() end)

    assert conn.status == 503
    assert micros < 2_500_000
  end

  test "a raising repo answers with no error detail" do
    with_config(:lagrange_kernel, repo: Raising)

    assert %{status: 503, resp_body: "unavailable: repo"} = health()
  end

  test "another path or method passes through" do
    assert %{halted: false, state: :unset} = health(:get, "/healthy")
    assert %{halted: false, state: :unset} = health(:post)
  end

  @tag subject: "platform/FR-094/S1/an-anonymous-answer-says-nothing-of-tracing"
  test "an anonymous answer says nothing of tracing or exports" do
    with_config(:lagrange_kernel, repo: Answering)

    conn = health()

    assert get_resp_header(conn, "x-lagrange-tracing") == []
    assert get_resp_header(conn, "x-lagrange-last-export") == []
  end
end
