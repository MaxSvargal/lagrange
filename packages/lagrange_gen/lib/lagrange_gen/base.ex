defmodule LagrangeGen.Base do
  @moduledoc """
  The base template under `priv/base/`: one Phoenix application that renders
  as a website (`plain`) or a web app (`live`).

  A file ending `.eex` branches on the assigns, so it is rendered and written
  without the suffix. Any other file is spelled for the application. `__app__`
  in a path is the application's name. `assets/js/` is written only for `live`.
  """
  @moduledoc tier: :public

  @root Path.expand("../../priv/base", __DIR__)
  @listing @root
           |> Path.join("**/*")
           |> Path.wildcard(match_dot: true)
           |> Enum.filter(&File.regular?/1)
           |> Enum.map(&Path.relative_to(&1, @root))
           |> Enum.sort()

  @defaults [
    port: 4000,
    operations?: false,
    routes: "",
    paths: [{"/", "/"}],
    html_attrs: ~s( lang="en"),
    body_attrs: "",
    viewport: ~s(\n    <meta name="viewport" content="width=device-width, initial-scale=1" />),
    head: "",
    title: ~s("Home"),
    body_end: "",
    dev_config: ""
  ]

  for relative <- @listing do
    source = Path.join(@root, relative)
    @external_resource source

    if Path.extname(relative) == ".eex" do
      defp render_file(unquote(relative), var!(assigns)) do
        _ = var!(assigns)
        unquote(EEx.compile_file(source, engine: EEx.SmartEngine))
      end
    else
      defp render_file(unquote(relative), assigns),
        do: spell(unquote(File.read!(source)), assigns)
    end
  end

  @doc false
  def __mix_recompile__? do
    @root
    |> Path.join("**/*")
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Enum.map(&Path.relative_to(&1, @root))
    |> Enum.sort() != @listing
  end

  @doc "The router plug that gives each visit an id in the session."
  def visitor_plug do
    """
      defp visitor(conn, _opts) do
        case get_session(conn, :visitor_id) do
          nil ->
            put_session(
              conn,
              :visitor_id,
              Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)
            )

          _already_issued ->
            conn
        end
      end
    """
  end

  @doc """
  The tree for `app` on `render` (`"plain"` or `"live"`), as `path => contents`.
  `assigns` overrides the defaults: `port`, `operations?`, `routes`, `paths`,
  `html_attrs`, `body_attrs`, `viewport`, `head`, `title`, `body_end`,
  `dev_config`. `plan` gives the paths the pages test visits when `paths` is
  not given. `paths` is a list of paths or `{path, expected}`
  pairs, or such a list as Elixir source.
  """
  @spec files(String.t(), String.t(), keyword()) :: %{String.t() => String.t()}
  def files(app, render, assigns \\ []) when render in ["plain", "live"] do
    live? = render == "live"
    names = LagrangeApp.Naming.names(app)
    otp = names.prefix

    assigns =
      @defaults
      |> Keyword.merge(if plan = assigns[:plan], do: [paths: paths(plan)], else: [])
      |> Keyword.merge(Keyword.delete(assigns, :plan))
      |> Keyword.merge(app: app, otp: otp, web: inspect(names.web), live?: live?)

    for relative <- @listing,
        live? or not String.starts_with?(relative, "assets/js/"),
        into: %{} do
      {relative |> String.replace_suffix(".eex", "") |> String.replace("__app__", app),
       render_file(relative, assigns)}
    end
  end

  # The `{path, expected}` pairs the generated pages test visits, in plan
  # order: a signed-out visitor at a page `plan` keeps for members is expected
  # at `/sign-in`, at every other page at its own address (`platform/FR-241`).
  defp paths(%LagrangeGen.Plan{pages: []}), do: [{"/", "/"}]

  defp paths(%LagrangeGen.Plan{} = plan) do
    members = LagrangeGen.Plan.members_pages(plan)

    for %{"path" => path} <- plan.pages,
        do: {path, if(path in members, do: "/sign-in", else: path)}
  end

  defp pairs(literal) when is_binary(literal), do: pairs(Code.string_to_quoted!(literal))

  defp pairs(paths) when is_list(paths) do
    paths
    |> Enum.map(fn
      {path, expected} -> {path, expected}
      path -> {path, path}
    end)
    |> inspect(limit: :infinity)
  end

  defp spell(source, assigns) do
    source
    |> LagrangeApp.Naming.spell(assigns[:otp], assigns[:app])
    |> String.replace("MY_APP_TEST_PORT", to_string(assigns[:port] + 1))
    |> String.replace("MY_APP_PORT", to_string(assigns[:port]))
    |> String.replace("MY_APP_PATHS", pairs(assigns[:paths]))
  end
end
