if Mix.env() == :test do
  defmodule LagrangeWeb.Surface.Test.Screen do
    @moduledoc """
    The `:screen` kind of `LagrangeWeb.Surface.Test` (`testing/FR-1013`):
    each item action every screen of the product's router declares, found on
    the record's card by its action key, asserted absent for an actor the
    policy refuses, and run as an actor the policy allows and asserted to
    have changed or removed the record. Delete is one of these actions.

    The `:screen` entry names the router as its `renderer` with
    `function: :__screens__`, the `endpoint` serving it, and a
    `fixture: {module, function}` that, given a screen key and an action,
    seeds and returns `%{record: record, allowed: actor, refused: actor}`.
    """

    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    @endpoint nil
    @confirm "#action-confirm-modal form"

    @doc false
    @spec declarations() :: [{String.t(), {map(), atom()}}]
    def declarations do
      {router, function} = LagrangeWeb.Surface.Test.renderer(:screen)

      for screen <- apply(router, function, []),
          {action, _config} <- screen.module.item_actions([]),
          do: {"#{screen.key}/#{action}", {screen, action}}
    end

    @doc false
    @spec planned() :: [{String.t(), atom()}]
    def planned,
      do: for({_key, {screen, action}} <- declarations(), do: {"#{screen.key}", action})

    @doc false
    @spec check(String.t(), atom(), keyword()) :: :ok | {:error, String.t()}
    def check(key, action, _opts) do
      case List.keyfind(declarations(), "#{key}/#{action}", 0) do
        {_key, {screen, action}} -> run(screen, action)
        nil -> {:error, "#{key}/#{action} is not a declared screen action"}
      end
    end

    defp run(screen, action) do
      entry = LagrangeWeb.Surface.Test.entry(:screen)
      {module, function} = entry.fixture

      %{record: record, allowed: allowed, refused: refused} =
        apply(module, function, [screen.key, action])

      control = ~s|[phx-value-action-key="#{action}"]|

      with {:ok, view} <- card(entry.endpoint, screen, record, refused),
           :ok <- absent(view, control, screen, action),
           {:ok, view} <- card(entry.endpoint, screen, record, allowed),
           :ok <- press(view, control, screen, action) do
        ran(record, screen, action)
      end
    end

    defp absent(view, control, screen, action) do
      if has_element?(view, control),
        do: {:error, "#{screen.key}/#{action}: drawn for an actor the policy refuses"},
        else: :ok
    end

    defp card(endpoint, screen, record, actor) do
      [key] = Ash.Resource.Info.primary_key(record.__struct__)
      path = "#{screen.path}/#{Map.fetch!(record, key)}/show"

      build_conn()
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(actor)
      |> dispatch(endpoint, :get, path)
      |> live()
      |> case do
        {:ok, view, _html} -> {:ok, view}
        other -> {:error, "#{screen.key}: #{path} drew no card: #{inspect(other)}"}
      end
    end

    defp press(view, control, screen, action) do
      if has_element?(view, control) do
        view |> element(control) |> render_click()
        if has_element?(view, @confirm), do: view |> form(@confirm) |> render_submit()
        :ok
      else
        {:error, "#{screen.key}/#{action}: no control for an actor the policy allows"}
      end
    end

    defp ran(record, screen, action) do
      case Ash.reload(record, authorize?: false) do
        {:ok, reloaded} ->
          if values(reloaded) == values(record),
            do: {:error, "#{screen.key}/#{action}: pressed, but the record did not change"},
            else: :ok

        {:error, _gone} ->
          :ok
      end
    end

    defp values(record) do
      names = for attribute <- Ash.Resource.Info.attributes(record.__struct__), do: attribute.name
      Map.take(record, names)
    end
  end
end
