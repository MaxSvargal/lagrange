defmodule Axonn.Config do
  @moduledoc """
  The application environment as the platform reads it (`testing/FR-025`).
  Compiled for `:test`, a value a test set with the test kit's `with_config/2` is
  read first, from the calling process or a process along its
  `Axonn.Owner.chain/0`, then from the `async: false` test that set it; compiled for
  any other environment, these are `Application.get_env/3`, `fetch_env/2` and
  `fetch_env!/2`.
  """

  if Mix.env() == :test do
    @doc "The value of `key` under `app`, or `default`."
    @spec get_env(atom(), term(), term()) :: term()
    def get_env(app, key, default \\ nil) do
      case override(app, key) do
        {:ok, value} -> value
        :unset -> default
        :error -> Application.get_env(app, key, default)
      end
    end

    @doc "`{:ok, value}` of `key` under `app`, or `:error`."
    @spec fetch_env(atom(), term()) :: {:ok, term()} | :error
    def fetch_env(app, key) do
      case override(app, key) do
        {:ok, _} = found -> found
        :unset -> :error
        :error -> Application.fetch_env(app, key)
      end
    end

    @doc "The value of `key` under `app`; raises when it is not set."
    @spec fetch_env!(atom(), term()) :: term()
    def fetch_env!(app, key) do
      case override(app, key) do
        {:ok, value} ->
          value

        :unset ->
          raise ArgumentError, "#{inspect(key)} under #{inspect(app)} is unset for this test"

        :error ->
          Application.fetch_env!(app, key)
      end
    end

    @doc false
    def override(app, key) do
      Axonn.Owner.chain()
      |> Enum.concat([Process.whereis(__MODULE__.Shared)])
      |> Enum.find_value(:error, &overridden(&1, app, key))
    end

    @doc false
    def overrides(app) do
      Axonn.Owner.chain()
      |> Enum.concat([Process.whereis(__MODULE__.Shared)])
      |> Enum.reverse()
      |> Enum.reduce(%{}, &Map.merge(&2, entries(&1, app) || %{}))
    end

    defp overridden(pid, app, key) when is_pid(pid) do
      case entries(pid, app) do
        %{^key => {__MODULE__, :unset}} -> :unset
        %{^key => value} -> {:ok, value}
        _ -> nil
      end
    end

    defp overridden(_name, _app, _key), do: nil

    defp entries(pid, app) when is_pid(pid) do
      if pid == self() do
        Process.get({__MODULE__, app})
      else
        case Process.info(pid, :dictionary) do
          {:dictionary, dictionary} ->
            List.keyfind(dictionary, {__MODULE__, app}, 0, {nil, nil}) |> elem(1)

          nil ->
            nil
        end
      end
    end

    defp entries(_name, _app), do: nil
  else
    @doc "The value of `key` under `app`, or `default`."
    @spec get_env(atom(), term(), term()) :: term()
    defdelegate get_env(app, key, default \\ nil), to: Application

    @doc "`{:ok, value}` of `key` under `app`, or `:error`."
    @spec fetch_env(atom(), term()) :: {:ok, term()} | :error
    defdelegate fetch_env(app, key), to: Application

    @doc "The value of `key` under `app`; raises when it is not set."
    @spec fetch_env!(atom(), term()) :: term()
    defdelegate fetch_env!(app, key), to: Application
  end
end
