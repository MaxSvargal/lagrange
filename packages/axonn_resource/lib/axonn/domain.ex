defmodule Axonn.Domain do
  @moduledoc """
  An L1 domain that is also a boundary (`verification/FR-086`).

  `use Ash.Domain` and `use Boundary` both write `@opts` and read it in their
  own `@before_compile`, so the later `use` would hand the other library the
  wrong options. This macro applies both and restores each library's options
  before that library's hook runs.

      use Axonn.Domain,
        ash: [fragments: [...]],
        boundary: [check: [in: false, out: false]]

  `ash:` goes to `use Ash.Domain` and `boundary:` to `use Boundary`, unchanged.
  `boundary:` defaults to the opt-out; write it out so the opt-out is counted.
  """

  defmacro __using__(opts) do
    ash = Keyword.get(opts, :ash, [])
    boundary = Keyword.get(opts, :boundary, check: [in: false, out: false])

    quote do
      @before_compile {Axonn.Domain, :__restore_ash__}
      use Ash.Domain, unquote(ash)
      @axonn_domain_ash @opts

      @before_compile {Axonn.Domain, :__restore_boundary__}
      use Boundary, unquote(boundary)
      @axonn_domain_boundary @opts
    end
  end

  @doc false
  defmacro __restore_ash__(_env) do
    quote do: Module.put_attribute(__MODULE__, :opts, @axonn_domain_ash)
  end

  @doc false
  defmacro __restore_boundary__(_env) do
    quote do: Module.put_attribute(__MODULE__, :opts, @axonn_domain_boundary)
  end
end
