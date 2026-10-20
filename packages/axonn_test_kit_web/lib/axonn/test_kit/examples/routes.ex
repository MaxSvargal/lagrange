if Mix.env() == :test do
  defmodule Axonn.Examples.Routes do
    @moduledoc """
    `use Axonn.Examples.Routes, router: R, endpoint: E, requires: hooks, sign_in: path`:
    for every live route of `R`, a signed-out visit (`verification/FR-060`).
    A route whose `live_session` mounts one of `requires` (`{module, arg}`
    `on_mount` hooks) redirects to `sign_in`; any other route is public and
    mounts. Path parameters are filled with fresh ids. A public route with a
    path parameter, and every route's other-tenant case, names no record to
    build and is listed by `__axonn_underivable__/0`.
    """

    defmacro __using__(opts) do
      router = Macro.expand(Keyword.fetch!(opts, :router), __CALLER__)
      endpoint = Macro.expand(Keyword.fetch!(opts, :endpoint), __CALLER__)
      requires = Axonn.Examples.Literal.value(Keyword.fetch!(opts, :requires), __CALLER__)
      sign_in = Keyword.fetch!(opts, :sign_in)
      {examples, underivable} = plan(router, requires)

      tests =
        for {path, kind} <- examples do
          quote do
            @tag subject: unquote("#{inspect(router)}#{path}/signed_out")
            test unquote("#{path} signed out"), context do
              Axonn.Examples.Routes.run(
                @endpoint,
                unquote(path),
                unquote(kind),
                unquote(sign_in),
                context
              )
            end
          end
        end

      quote do
        use ExUnit.Case, async: true

        @endpoint unquote(endpoint)

        setup tags do
          Axonn.Engine.Test.Glue.impl().sandbox(tags)
          :ok
        end

        @doc false
        def __axonn_underivable__, do: unquote(Macro.escape(underivable))

        unquote_splicing(tests)
      end
    end

    @doc false
    @spec plan(module(), [term()]) ::
            {[{String.t(), :redirects | :mounts}], [{String.t(), String.t()}]}
    def plan(router, requires) do
      results =
        for %{metadata: %{phoenix_live_view: {_view, _action, _opts, session}}, path: path} <-
              Phoenix.Router.routes(router) do
          guarded? = Enum.any?(hooks(session), &(&1 in requires))
          params? = String.contains?(path, ":")

          cond do
            guarded? ->
              {:example, {path, :redirects}}

            params? ->
              {:underivable, {path, "a public route with a path parameter names no record"}}

            true ->
              {:example, {path, :mounts}}
          end
        end

      {for({:example, example} <- results, do: example),
       for({:underivable, entry} <- results, do: entry)}
    end

    defp hooks(%{extra: %{on_mount: hooks}}), do: Enum.map(hooks, & &1.id)
    defp hooks(_session), do: []

    @doc false
    @spec run(module(), String.t(), :redirects | :mounts, String.t(), map()) :: :ok
    def run(endpoint, path, kind, sign_in, _context) do
      conn = Phoenix.ConnTest.dispatch(Phoenix.ConnTest.build_conn(), endpoint, :get, fill(path))

      case kind do
        :redirects ->
          location = conn |> Plug.Conn.get_resp_header("location") |> List.first()

          unless conn.status in [302, 303] and location == sign_in,
            do:
              raise(ExUnit.AssertionError,
                message:
                  "#{path} signed out: expected a redirect to #{sign_in}, got #{conn.status} #{inspect(location)}"
              )

        :mounts ->
          unless conn.status == 200,
            do:
              raise(ExUnit.AssertionError,
                message:
                  "#{path} signed out: expected the public route to mount, got #{conn.status}"
              )
      end

      :ok
    end

    defp fill(path) do
      path
      |> String.split("/")
      |> Enum.map_join("/", fn
        ":" <> _ -> Ash.UUID.generate()
        segment -> segment
      end)
    end
  end
end
