defmodule Mix.Tasks.AxonnGen.New do
  @example "mix axonn_gen.new shop --render live --app shop"
  @moduledoc """
  Writes a new application from the base template, with one home page
  (`design/FR-327`). Its `mix.exs` names `axonn_app` and `axonn_gen` by
  version (`platform/FR-014`).

  `--render plain` serves pages from a controller and loads no client;
  `--render live` serves them as LiveViews. `--app` names the OTP
  application, the directory's name by default.

  ```bash
  #{@example}
  ```
  """
  @shortdoc "Writes a new application from the base template"

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, args} = OptionParser.parse!(argv, strict: [render: :string, app: :string])

    dir =
      case args do
        [dir] -> Path.expand(dir)
        _other -> Mix.raise("Usage: #{@example}")
      end

    render = opts[:render] || "plain"

    unless render in ~w(plain live),
      do: Mix.raise("--render is plain or live, not #{inspect(render)}")

    app = opts[:app] || Path.basename(dir)

    unless AxonnApp.Naming.identifier(app) == {:ok, app},
      do:
        Mix.raise(
          "#{inspect(app)} cannot be an application name: " <>
            "use lowercase letters, digits and underscores"
        )

    web = Macro.camelize(app) <> "Web"

    app
    |> AxonnGen.Base.files(render, routes: route(render), paths: ~s(["/"]))
    |> Map.merge(home(app, web, render))
    |> Map.put("priv/static/assets/app.css", "")
    |> Enum.each(fn {path, contents} ->
      target = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(target))
      File.write!(target, contents)
    end)

    Mix.shell().info("Wrote a #{render} application, #{app}, to #{dir}")
  end

  defp route("plain"), do: ~s(    get "/", PageController, :home)
  defp route("live"), do: ~s(    live "/", HomeLive)

  defp home(app, web, "plain") do
    %{
      "lib/#{app}_web/controllers/page_controller.ex" => """
      defmodule #{web}.PageController do
        use #{web}, :controller

        def home(conn, _params), do: render(conn, :home)
      end
      """,
      "lib/#{app}_web/controllers/page_html/home.html.heex" => template()
    }
  end

  defp home(app, web, "live") do
    %{
      "lib/#{app}_web/live/home_live.ex" => """
      defmodule #{web}.HomeLive do
        use #{web}, :live_view

        @impl true
        def render(assigns), do: #{web}.PageHTML.home(assigns)
      end
      """,
      "lib/#{app}_web/controllers/page_html/home.html.heex" => template()
    }
  end

  defp template, do: "<main>\n  <h1>Home</h1>\n</main>\n"
end
