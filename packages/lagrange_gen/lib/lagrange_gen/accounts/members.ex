defmodule LagrangeGen.Accounts.Members do
  @moduledoc """
  The router of an application whose plan keeps pages for members
  (`platform/FR-240`): a `:members` pipeline through `MyAppWeb.Members`, and
  each members' route moved out of the open scopes into one scope piped
  through it, its live routes in a `live_session` mounting the same check.
  The scope sits after the sign-in routes, which stay open. Applying it again
  changes nothing.
  """

  alias LagrangeGen.Plan

  @doc "`files` with the members' routes of `plan` behind sign-in."
  @spec wire(%{Path.t() => String.t()}, String.t(), Plan.t()) :: %{Path.t() => String.t()}
  def wire(files, app, %Plan{} = plan) do
    case Plan.members_pages(plan) do
      [] ->
        files

      paths ->
        files
        |> update("lib/#{app}_web/router.ex", &router(&1, app, paths))
        |> update("test/pages_test.exs", &pages_test(&1, paths))
    end
  end

  defp update(files, path, fun) do
    case files do
      %{^path => source} -> Map.put(files, path, fun.(source))
      _absent -> files
    end
  end

  # The pages test `source` expecting a signed-out visitor at each of `paths`
  # on `/sign-in` (`platform/FR-241`): its `{path, path}` pairs become
  # `{path, "/sign-in"}`. A test without pairs is left as it is.
  defp pages_test(source, paths) do
    Enum.reduce(paths, source, fn path, source ->
      quoted = inspect(path)
      String.replace(source, "{#{quoted}, #{quoted}}", ~s({#{quoted}, "/sign-in"}))
    end)
  end

  @doc "The router `source` of `app` with the routes of `paths` behind sign-in."
  @spec router(String.t(), String.t(), [String.t()]) :: String.t()
  def router(source, app, paths) do
    web = Macro.camelize(app) <> "Web"
    {kept, open} = split(source, web)
    {moved, open} = take(open, paths)

    open = String.replace(open, ~r/\n\n\n+/, "\n\n")

    placed =
      case {kept, moved} do
        {_kept, []} -> nil
        {nil, moved} -> open |> pipeline(web) |> place(scope(web, moved, []), web)
        {kept, moved} -> place(open, scope(web, moved, kept), web)
      end

    placed || source
  end

  defp head(web), do: ~s(  scope "/", #{web} do\n    pipe_through [:browser, :members]\n)

  # The members' scope, as the routes it holds, and the source without it.
  defp split(source, web) do
    case Regex.run(~r/\n#{Regex.escape(head(web))}.*?\n  end\n/s, source, return: :index) do
      [{at, length}] ->
        block = binary_part(source, at, length)

        rest =
          binary_part(source, 0, at) <>
            binary_part(source, at + length, byte_size(source) - at - length)

        {routes(block), rest}

      nil ->
        {nil, source}
    end
  end

  defp routes(block) do
    for [line] <- Regex.scan(~r/^ +(?:get|live) "[^"]*",[^\n]*$/m, block),
        do: String.trim(line)
  end

  defp take(source, paths) do
    Enum.reduce(paths, {[], source}, fn path, {moved, source} ->
      pattern = ~r/^    (?:get|live) "#{Regex.escape(path)}",[^\n]*\n/m

      lines = for [line] <- Regex.scan(pattern, source), do: String.trim(line)
      {moved ++ lines, Regex.replace(pattern, source, "")}
    end)
  end

  defp scope(web, moved, kept) do
    routes = Enum.uniq(List.wrap(kept) ++ moved)
    {live, plain} = Enum.split_with(routes, &String.starts_with?(&1, "live "))

    session =
      if live == [],
        do: [],
        else: [
          "\n    live_session :members, on_mount: #{web}.Members do\n",
          Enum.map(live, &"      #{&1}\n"),
          "    end\n"
        ]

    IO.iodata_to_binary([
      "\n",
      head(web),
      "\n",
      Enum.map(plain, &"    #{&1}\n"),
      session,
      "  end\n"
    ])
  end

  defp pipeline(source, web) do
    Regex.replace(
      ~r/(  pipeline :browser do\n.*?\n  end\n)/s,
      source,
      "\\1\n  pipeline :members do\n    plug #{web}.Members\n  end\n",
      global: false
    )
  end

  # After the sign-in routes' scope, so `/sign-in` is never behind sign-in;
  # nil without one, so no route moved out is lost.
  defp place(source, scope, web) do
    auth =
      ~r/  scope "\/", #{web} do\n    pipe_through :browser\n(?:(?!  end\n).)*?    get "\/sign-up", AuthController[^\n]*\n(?:(?!  end\n).)*?  end\n/s

    case Regex.run(auth, source, return: :index) do
      [{at, length}] ->
        binary_part(source, 0, at + length) <>
          scope <> binary_part(source, at + length, byte_size(source) - at - length)

      nil ->
        nil
    end
  end
end
