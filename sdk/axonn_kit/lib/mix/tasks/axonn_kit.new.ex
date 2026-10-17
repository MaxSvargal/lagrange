defmodule Mix.Tasks.AxonnKit.New do
  @example "mix axonn_kit.new shop --render live --app shop"
  @moduledoc """
  Writes a new application from the base template, with one home page and
  the kit vendored under `vendor/axonn_kit` (`design/FR-327`).

  `--render plain` serves pages from a controller and loads no client;
  `--render live` serves them as LiveViews. `--app` names the OTP
  application, the directory's name by default.

  ```bash
  #{@example}
  ```
  """
  @shortdoc "Writes a new application from the base template"

  use Mix.Task

  @kit Path.expand("../../..", __DIR__)
  @kit_files ~w(mix.exs .formatter.exs README.md LICENSE lib priv)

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

    unless AxonnKit.Naming.identifier(app) == {:ok, app},
      do:
        Mix.raise(
          "#{inspect(app)} cannot be an application name: " <>
            "use lowercase letters, digits and underscores"
        )

    web = Macro.camelize(app) <> "Web"

    app
    |> AxonnKit.Base.files(render, routes: route(render), paths: ~s(["/"]))
    |> Map.merge(home(app, web, render))
    |> Map.put("priv/static/assets/app.css", "")
    |> Enum.each(fn {path, contents} ->
      target = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(target))
      File.write!(target, contents)
    end)

    vendor(dir)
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

  defp vendor(dir) do
    target = Path.join(dir, "vendor/axonn_kit")

    for name <- @kit_files, source = Path.join(@kit, name), File.exists?(source) do
      File.mkdir_p!(target)
      File.cp_r!(source, Path.join(target, name))
    end
  end
end
