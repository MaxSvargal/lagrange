defmodule LagrangeTestKit.Fixtures do
  @moduledoc """
  An expensive fixture built once per test module (`testing/FR-1100`), and a
  module's database world built once and rolled back after each test
  (`testing/FR-1534`).

      setup_all do
        LagrangeTestKit.Fixtures.once(:tree, build: &Tree.render/0, teardown: &File.rm_rf!/1)
      end
  """
  @moduledoc tier: :public

  alias Ecto.Adapters.SQL

  @savepoint "lagrange_world"
  @refused [:committing, :real_schemas]

  @doc """
  Builds the fixture `name` with `build:` (a function of no arguments) for the
  calling `setup_all` and returns `{:ok, [{name, value}]}`, so every test of
  the module finds it in its context. `teardown:` (a function of the value)
  runs after the module's last test, whether the tests pass or not. A builder
  that raises fails the module once, naming the fixture, and no test runs.

  The fixture is shared by every test of the module, so it is read-only: a
  test that writes to it copies it first, and a fixture each test writes to
  belongs in `setup`.
  """
  @spec once(atom(), keyword()) :: {:ok, keyword()}
  def once(name, opts) when is_atom(name) do
    build = Keyword.fetch!(opts, :build)
    value = build!(name, build)
    if teardown = opts[:teardown], do: ExUnit.Callbacks.on_exit(fn -> teardown.(value) end)
    {:ok, [{name, value}]}
  end

  @doc """
  Builds the database world `name` once for a module using
  `LagrangeTestKit.DataCase`: called from `setup_all`, it checks out one
  sandbox connection of `repo:` for the module, runs `build:` (a function of
  no arguments) on it and returns `{:ok, [{name, value}, {:lagrange_world,
  world}]}`. Each test of the module runs on that connection inside a
  savepoint, rolled back after the test whether it passed or not, so every
  test starts from the rows `build:` wrote. The world is rolled back after
  the module's last test. A module tagged `:committing` or `:real_schemas`
  is refused.
  """
  @spec world(atom(), keyword()) :: {:ok, keyword()}
  def world(name, opts) when is_atom(name) do
    repo = Keyword.fetch!(opts, :repo)
    build = Keyword.fetch!(opts, :build)
    refuse!(name, Process.get(LagrangeTestKit.DataCase, %{}))

    owner = SQL.Sandbox.start_owner!(repo, shared: false)
    ExUnit.Callbacks.on_exit(fn -> SQL.Sandbox.stop_owner(owner) end)
    value = build!(name, build)
    {:ok, [{name, value}, {:lagrange_world, %{repo: repo, owner: owner}}]}
  end

  @doc false
  @spec enter(map()) :: :ok
  def enter(%{repo: repo, owner: owner}) do
    :ok = SQL.Sandbox.allow(repo, owner, self())
    query!(repo, "SAVEPOINT #{@savepoint}")
    ExUnit.Callbacks.on_exit(fn -> leave(repo, owner) end)
  end

  defp leave(repo, owner) do
    :ok = SQL.Sandbox.allow(repo, owner, self())
    query!(repo, "ROLLBACK TO SAVEPOINT #{@savepoint}")
    query!(repo, "RELEASE SAVEPOINT #{@savepoint}")
  end

  defp query!(repo, sql), do: SQL.query!(repo, sql, [], sandbox_subtransaction: false)

  defp refuse!(name, tags) do
    case Enum.find(@refused, &tags[&1]) do
      nil ->
        :ok

      tag ->
        raise "world #{inspect(name)} cannot run in a module tagged #{inspect(tag)}: " <>
                "it needs a connection outside the sandbox"
    end
  end

  defp build!(name, build) do
    build.()
  rescue
    error ->
      reraise RuntimeError,
              [message: "fixture #{inspect(name)} failed to build: #{Exception.message(error)}"],
              __STACKTRACE__
  end
end
