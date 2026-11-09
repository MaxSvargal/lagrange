defmodule Lagrange.Hosting.PreviewFrameTest do
  use ExUnit.Case, async: false

  alias Lagrange.Hosting.ApplicationEnv
  alias Lagrange.Hosting.Routing

  @variable "LAGRANGE_PREVIEW_FRAME_ANCESTORS"

  defmodule StudioEndpoint do
    def url, do: "https://studio.example"
  end

  defp served_policy(value) do
    router = LagrangeGen.Base.files("tasks", "plain")["lib/tasks_web/router.ex"]
    [policy] = Regex.run(~r/"base-uri 'self'; frame-ancestors ".*?";"/s, router)

    {served, 0} = System.cmd("elixir", ["-e", "IO.write(#{policy})"], env: [{@variable, value}])
    served
  end

  defp sourced(path, variable \\ @variable) do
    {value, 0} =
      System.cmd("sh", ["-c", ~s(set -a; . "$1"; set +a; printf %s "$#{variable}"), "sh", path])

    value
  end

  defp studio_on_endpoint do
    LagrangeTestKit.Config.with_config(:lagrange_web_kit, %{endpoint: StudioEndpoint})

    start_supervised!(%{
      id: :studio,
      start: {Agent, :start_link, [fn -> nil end, [name: StudioEndpoint]]}
    })
  end

  test "a generated application with no ancestors named can be framed only by itself" do
    assert served_policy(nil) == "base-uri 'self'; frame-ancestors 'self';"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "the studio frames the preview through the value hosting writes", %{tmp_dir: dir} do
    studio_on_endpoint()

    LagrangeTestKit.Config.with_config(:lagrange_hosting, %{
      Routing => [platform_host: "apex.example", platform_origins: ["studio.example"]]
    })

    {:ok, path} = ApplicationEnv.install(dir, [])

    assert served_policy(sourced(path)) ==
             "base-uri 'self'; frame-ancestors https://studio.example https://apex.example 'self';"

    assert File.stat!(path).mode |> Bitwise.band(0o777) == 0o600
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "an application generated before the rename reads the old name", %{tmp_dir: dir} do
    studio_on_endpoint()

    {:ok, path} = ApplicationEnv.install(dir, [])

    assert sourced(path, "AXONN_PREVIEW_FRAME_ANCESTORS") == sourced(path)
    assert sourced(path) =~ "https://studio.example"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a project's stored secrets keep the frame ancestors beside them", %{tmp_dir: dir} do
    studio_on_endpoint()

    {:ok, path} = ApplicationEnv.install(dir, [%{name: "API_KEY", secret: "k"}])

    assert File.read!(path) =~ "API_KEY='k'\n"
    assert sourced(path) =~ "https://studio.example"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a stopped endpoint and no platform hosts write no ancestors", %{tmp_dir: dir} do
    LagrangeTestKit.Config.with_config(:lagrange_web_kit, %{endpoint: StudioEndpoint})
    LagrangeTestKit.Config.with_config(:lagrange_hosting, %{Routing => []})

    {:ok, path} = ApplicationEnv.install(dir, [])

    refute File.read!(path) =~ @variable
  end
end
