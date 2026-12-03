defmodule Lagrange.Owner do
  @moduledoc """
  The test a process runs as (`testing/FR-029`). Compiled for `:test`, these
  are the test kit's `LagrangeTestKit.Owner`, which finds the owner along
  `$callers`, `$ancestors` and the owner key a carrier put, and registers a
  process that finds one under it so the kit can drain or stop it when the
  test ends. Compiled for any other
  environment, the chain is the calling process and its `$callers`, and
  there is no owner.
  """
  @moduledoc tier: :public

  use Boundary, check: [in: false, out: false]

  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Owner) do
    alias LagrangeTestKit.Owner

    @doc "The test the calling process runs as, or `nil`; registers the caller under it."
    @spec lookup() :: pid() | nil
    defdelegate lookup(), to: Owner

    @doc false
    @spec chain() :: [pid()]
    defdelegate chain(), to: Owner

    @doc "What a process started outside the caller's tree needs to run as the caller."
    @spec carry() :: [pid()]
    defdelegate carry(), to: Owner

    @doc """
    Runs the calling process as what `carry/0` returned, or as `owner`. With
    `drain: module`, the test kit calls `module.drain(owner)` at the owner's
    exit instead of stopping the process.
    """
    @spec adopt([pid()] | pid() | nil, keyword()) :: :ok
    defdelegate adopt(carried, opts \\ []), to: Owner

    @doc "The owner the process `pid` is registered under, or `nil`."
    @spec owner_of(pid()) :: pid() | nil
    defdelegate owner_of(pid), to: Owner

    @doc "Runs `fun` as `caller` and the test it runs as, for one call into a long-lived process."
    @spec as(pid(), (-> result)) :: result when result: term()
    defdelegate as(caller, fun), to: Owner
  else
    @doc false
    @spec chain() :: [pid()]
    def chain, do: [self() | Process.get(:"$callers", [])]

    @doc "What a process started outside the caller's tree needs to run as the caller."
    @spec carry() :: [pid()]
    def carry, do: [self() | Process.get(:"$callers", [])]

    @doc "Runs the calling process as what `carry/0` returned."
    @spec adopt([pid()] | pid() | nil, keyword()) :: :ok
    def adopt(carried, opts \\ [])
    def adopt(nil, _opts), do: :ok
    def adopt(pid, opts) when is_pid(pid), do: adopt([pid], opts)

    def adopt(carried, _opts) when is_list(carried) do
      Process.put(:"$callers", Enum.uniq(Process.get(:"$callers", []) ++ carried))
      :ok
    end

    @doc false
    def owner_of(_pid), do: nil

    @doc false
    def lookup, do: nil

    @doc "Runs `fun`."
    @spec as(pid(), (-> result)) :: result when result: term()
    def as(_caller, fun), do: fun.()
  end
end
