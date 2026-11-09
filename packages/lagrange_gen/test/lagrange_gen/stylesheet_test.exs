defmodule LagrangeGen.StylesheetTest do
  @moduledoc "`platform/FR-106`: a generated app compiles its stylesheet with the Tailwind CLI and serves it."
  use ExUnit.Case, async: true
  import Plug.Test

  alias LagrangeGen.Base

  @app "shop_floor"
  @cli System.get_env("MIX_TAILWIND_PATH")

  defp config(files, dir) do
    for {path, contents} <- files do
      target = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(target))
      File.write!(target, contents)
    end

    Config.Reader.read!(Path.join(dir, "config/config.exs"), env: :dev)
  end

  defp keyword(source, key) do
    {_ast, found} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk(nil, fn
        {^key, value} = node, nil -> {node, value}
        node, found -> {node, found}
      end)

    found
  end

  defp static_options(endpoint) do
    {_ast, options} =
      endpoint
      |> Code.string_to_quoted!()
      |> Macro.prewalk(nil, fn
        {:plug, _meta, [{:__aliases__, _, [:Plug, :Static]}, options]} = node, nil ->
          {node, options}

        node, found ->
          {node, found}
      end)

    options
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-106/S1"
  @tag subject: "platform/FR-106/S1/both-renders-compile-to-the-linked-path"
  test "both renders compile assets/css/app.css to the stylesheet the layout links", %{
    tmp_dir: dir
  } do
    for render <- ["plain", "live"] do
      files = Base.files(@app, render)
      config = config(files, Path.join(dir, render))

      assert files["assets/css/app.css"] =~ ~s(@import "tailwindcss")
      assert files["mix.exs"] =~ ~s({:tailwind, "~> 0.3")
      assert "--output=priv/static/assets/app.css" in config[:tailwind][:shop_floor][:args]

      assert files["lib/shop_floor_web/components/layouts/root.html.heex"] =~
               ~s(href={~p"/assets/app.css"})
    end
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-106/S3"
  @tag subject: "platform/FR-106/S3/the-watcher-and-the-reload-pattern"
  test "development watches the stylesheet and reloads what it compiled", %{tmp_dir: dir} do
    for render <- ["plain", "live"] do
      endpoint =
        config(Base.files(@app, render), Path.join(dir, render))[:shop_floor][
          ShopFloorWeb.Endpoint
        ]

      assert endpoint[:watchers][:tailwind] ==
               {Tailwind, :install_and_run, [:shop_floor, ~w(--watch)]}

      assert Enum.any?(
               endpoint[:live_reload][:patterns],
               &Regex.match?(&1, "priv/static/assets/app.css")
             )
    end
  end

  # Read when the test runs: `@cli` is `nil` in a build without the CLI, and
  # the type checker then warns that the skipped call passes `nil`.
  defp cli!, do: System.fetch_env!("MIX_TAILWIND_PATH")

  unless @cli && File.exists?(@cli),
    do: @tag(skip: "MIX_TAILWIND_PATH names no Tailwind CLI")

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-106/S2"
  @tag subject: "platform/FR-106/S2/assets-deploy-serves-a-template-s-utility"
  test "assets.deploy compiles a template's utility and the endpoint serves it", %{tmp_dir: dir} do
    files =
      Base.files(@app, "plain")
      |> Map.put(
        "lib/shop_floor_web/controllers/page_html/home.html.heex",
        ~s(<h1 class="text-3xl">Shop</h1>)
      )

    profile = config(files, dir)[:tailwind][:shop_floor]
    ["tailwind " <> deploy] = keyword(files["mix.exs"], :"assets.deploy")
    [@app | extra] = String.split(deploy)

    assert {_out, 0} =
             System.cmd(cli!(), profile[:args] ++ extra, cd: profile[:cd], stderr_to_stdout: true)

    options =
      files["lib/shop_floor_web/endpoint.ex"]
      |> static_options()
      |> Code.eval_quoted()
      |> elem(0)
      |> Keyword.put(:from, Path.join(dir, "priv/static"))

    conn = Plug.Static.call(conn(:get, "/assets/app.css"), Plug.Static.init(options))

    assert conn.status == 200
    assert conn.resp_body =~ ~r/\.text-3xl\{font-size:/
  end
end
