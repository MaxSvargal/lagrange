defmodule Lagrange.Loop.Database do
  @moduledoc """
  Which database the loop uses, for every command (`coding-loop/FR-758`):
  `LAGRANGE_LOOP_DATABASE_URL`, else the host profile's `database:`, else an
  `ecto://localhost/lagrange_loop` that already exists and answers, else the
  loop's own Postgres of `priv/compose.yaml`, on `127.0.0.1` at
  `LAGRANGE_LOOP_DB_PORT` (54329 by default).
  """
  @moduledoc tier: :internal

  @existing "ecto://localhost/lagrange_loop"
  @project "lagrange-loop"
  @port "54329"

  @type source :: :env | :profile | :existing | :own

  @doc "The source and URL for the profile's `database:` (`nil` when unset) under `env`."
  @spec resolve(String.t() | nil, map(), (String.t() -> boolean())) :: {source(), String.t()}
  def resolve(given, env, answers? \\ &answers?/1) do
    url = env["LAGRANGE_LOOP_DATABASE_URL"]

    cond do
      url not in [nil, ""] -> {:env, url}
      is_binary(given) -> {:profile, given}
      answers?.(@existing) -> {:existing, @existing}
      true -> {:own, own(env)}
    end
  end

  @doc "The URL of the loop's own Postgres under `env`."
  def own(env), do: "ecto://postgres:postgres@127.0.0.1:#{port(env)}/lagrange_loop"

  @doc """
  Makes the resolved database's server ready: starts the loop's own Postgres
  and waits until it accepts connections, or names the database it keeps.
  `docker:` is the docker executable, found on `PATH` by default.
  """
  @spec prepare({source(), String.t()}, map(), keyword()) ::
          {:ok, [String.t()]} | {:error, String.t()}
  def prepare(resolved, env, opts \\ [])

  def prepare({:existing, url}, _env, _opts),
    do: {:ok, ["the loop keeps its runs in #{url}, which already holds its database"]}

  def prepare({:own, _url}, env, opts) do
    compose = Application.app_dir(:lagrange_loop, "priv/compose.yaml")
    port = port(env)

    case Keyword.get_lazy(opts, :docker, fn -> System.find_executable("docker") end) do
      nil ->
        {:error,
         "the loop's own Postgres runs in Docker, and `docker` is not on PATH: " <>
           "install Docker (https://docs.docker.com/get-docker/), " <>
           "or set LAGRANGE_LOOP_DATABASE_URL to a Postgres server"}

      docker ->
        args = ["compose", "-p", @project, "-f", compose, "up", "-d", "--wait"]

        case Lagrange.Loop.Spawn.cmd(docker, args,
               deadline: 300_000,
               env: [{"LAGRANGE_LOOP_DB_PORT", port}],
               stderr_to_stdout: true
             ) do
          {_out, 0} ->
            {:ok,
             ["the loop's own Postgres runs on 127.0.0.1:#{port} (compose project #{@project})"]}

          {out, status} ->
            {:error,
             "`docker #{Enum.join(args, " ")}` exited #{status}: #{String.trim(out)}\n" <>
               "If port #{port} is taken, set LAGRANGE_LOOP_DB_PORT to a free one; " <>
               "or set LAGRANGE_LOOP_DATABASE_URL to a Postgres server"}
        end
    end
  end

  def prepare({_source, _url}, _env, _opts), do: {:ok, []}

  defp port(env) do
    case env["LAGRANGE_LOOP_DB_PORT"] do
      port when port in [nil, ""] -> @port
      port -> port
    end
  end

  defp answers?(url) do
    {:ok, _} = Application.ensure_all_started(:postgrex)

    opts =
      [types: Postgrex.DefaultTypes, connect_timeout: 2_000, timeout: 2_000]
      |> Keyword.merge(Ecto.Repo.Supervisor.parse_url(url))
      |> Postgrex.Utils.default_opts()

    case Postgrex.Protocol.connect(opts) do
      {:ok, state} ->
        Postgrex.Protocol.disconnect(%RuntimeError{message: "probed"}, state)
        true

      {:error, _} ->
        false
    end
  rescue
    _ -> false
  end
end
