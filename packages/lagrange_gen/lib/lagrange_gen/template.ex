defmodule LagrangeGen.Template do
  @moduledoc """
  A file under a package's `priv/templates` (`platform/FR-098`): plain Elixir written
  for `my_app`, which the caller spells. A block between a `# template: if flag?` line
  and a `# template: end` line, with an optional `# template: else`, is settled by `flags`,
  and its marker lines go.
  """

  @block ~r/^ *# template: if (\S+)\n(.*?)(?:^ *# template: else\n(.*?))?^ *# template: end\n/ms

  @doc "The template at `path` under `app`'s `priv/templates`, its blocks settled by `flags`."
  @spec read(atom(), Path.t(), keyword(boolean())) :: String.t()
  def read(app, path, flags \\ []) do
    flags = Map.new(flags, fn {flag, kept?} -> {Atom.to_string(flag), kept?} end)

    [:code.priv_dir(app), "templates", path]
    |> Path.join()
    |> File.read!()
    |> then(
      &Regex.replace(@block, &1, fn _block, flag, kept, otherwise ->
        if Map.fetch!(flags, flag), do: kept, else: otherwise
      end)
    )
  end
end
