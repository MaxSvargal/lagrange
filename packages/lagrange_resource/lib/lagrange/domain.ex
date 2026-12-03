defmodule Lagrange.Domain do
  @moduledoc """
  An L1 domain that is also a boundary (`verification/FR-086`).

  `use Ash.Domain` and `use Boundary` both write `@opts` and read it in their
  own `@before_compile`, so the later `use` would hand the other library the
  wrong options. This macro applies both and restores each library's options
  before that library's hook runs.

  Declare it as `use Lagrange.Domain, ash: [...], boundary: [...]`.

  `ash:` goes to `use Ash.Domain` and `boundary:` to `use Lagrange.Boundary`,
  unchanged, so a checked domain exports its modules by tier (`platform/FR-144`).
  `boundary:` is required, so an opt-out is always written where the ratchet
  counts it.
  """

  use Boundary, top_level?: true, check: [in: false, out: false]

  defmacro __using__(opts) do
    ash = opts |> Keyword.get(:ash, []) |> Keyword.put_new(:validate_config_inclusion?, false)

    boundary =
      Keyword.get_lazy(opts, :boundary, fn ->
        raise ArgumentError,
              "use Lagrange.Domain requires `boundary:`; write `boundary: [check: [in: false, out: false]]` to opt out"
      end)

    quote do
      @before_compile {Lagrange.Domain, :__restore_ash__}
      use Ash.Domain, unquote(ash)
      @lagrange_domain_ash @opts

      @before_compile {Lagrange.Domain, :__restore_boundary__}
      use Lagrange.Boundary, unquote(boundary)
      @lagrange_domain_boundary @opts
    end
  end

  @doc false
  defmacro __restore_ash__(_env) do
    quote do: Module.put_attribute(__MODULE__, :opts, @lagrange_domain_ash)
  end

  @doc false
  defmacro __restore_boundary__(_env) do
    quote do: Module.put_attribute(__MODULE__, :opts, @lagrange_domain_boundary)
  end
end
