defmodule Mix.Tasks.LagrangeGen.New do
  use Boundary, classify_to: LagrangeGen
  @example "mix lagrange_gen.new shop --render live --app shop"
  @moduledoc """
  Writes a new application from the base template, with one home page. It carries copies of `lagrange_app`, `lagrange_gen`,
  `lagrange_test_kit` and `gatehouse` under `vendor/`, with each package they name by a sibling path, which its `mix.exs` names by path
  (`platform/FR-015`, `testing/FR-057`), and a `mise.toml` with the pins of the
  Lagrange it came from and the `setup` task (`platform/FR-335`).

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

    unless LagrangeApp.Naming.identifier(app) == {:ok, app},
      do:
        Mix.raise(
          "#{inspect(app)} cannot be an application name: " <>
            "use lowercase letters, digits and underscores"
        )

    web = Macro.camelize(app) <> "Web"

    app
    |> LagrangeGen.Base.files(render, routes: route(render), paths: ~s(["/"]))
    |> Map.merge(home(app, web, render))
    |> Map.put("priv/static/assets/app.css", "")
    |> Map.merge(vendored())
    |> Map.merge(mise_toml())
    |> Enum.each(fn {path, contents} ->
      target = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(target))
      File.write!(target, contents)
    end)

    Mix.shell().info("Wrote a #{render} application, #{app}, to #{dir}")
  end

  defp mise_toml do
    case LagrangeGen.MiseToml.framework_path() do
      nil -> %{}
      path -> %{"mise.toml" => LagrangeGen.MiseToml.merge(nil, File.read!(path))}
    end
  end

  @top ["mix.exs", ".formatter.exs", "LICENSE", "README.md", "usage-rules.md"]

  defp vendored do
    gen = Path.expand("../../..", __DIR__)
    deps = Mix.Project.deps_paths()
    app = deps[:lagrange_app] || Path.expand("../lagrange_app", gen)
    kit = deps[:lagrange_test_kit] || Path.expand("../lagrange_test_kit", gen)
    gates = deps[:gatehouse] || Path.expand("../gatehouse", gen)

    packages =
      with_siblings(
        lagrange_app: app,
        lagrange_gen: gen,
        lagrange_test_kit: kit,
        gatehouse: gates
      )

    for {package, root} <- packages,
        relative <-
          @top ++
            Enum.map(
              Path.wildcard(Path.join(root, "{lib,priv}/**/*")),
              &Path.relative_to(&1, root)
            ),
        source = Path.join(root, relative),
        File.regular?(source),
        into: %{},
        do: {Path.join(["vendor", to_string(package), relative]), File.read!(source)}
  end

  defp with_siblings(packages) do
    siblings =
      for {_package, root} <- packages,
          [_, name] <-
            Regex.scan(~r{path: "\.\./([a-z_]+)"}, File.read!(Path.join(root, "mix.exs"))),
          package = String.to_atom(name),
          not Keyword.has_key?(packages, package),
          uniq: true,
          do: {package, Path.expand(Path.join("..", name), root)}

    if siblings == [], do: packages, else: with_siblings(packages ++ siblings)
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
