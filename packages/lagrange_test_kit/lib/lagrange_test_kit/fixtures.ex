defmodule LagrangeTestKit.Fixtures do
  @moduledoc """
  An expensive fixture built once per test module (`testing/FR-1100`).

      setup_all do
        LagrangeTestKit.Fixtures.once(:tree, build: &Tree.render/0, teardown: &File.rm_rf!/1)
      end
  """
  @moduledoc tier: :public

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

    value =
      try do
        build.()
      rescue
        error ->
          reraise RuntimeError,
                  [
                    message:
                      "fixture #{inspect(name)} failed to build: #{Exception.message(error)}"
                  ],
                  __STACKTRACE__
      end

    if teardown = opts[:teardown], do: ExUnit.Callbacks.on_exit(fn -> teardown.(value) end)
    {:ok, [{name, value}]}
  end
end
