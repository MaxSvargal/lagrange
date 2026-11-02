defmodule Gatehouse.SourceRules.Templates do
  @moduledoc """
  A generator's template is a file a parser and the formatter can read
  (`platform/FR-098`): a heredoc under the `lib:` globs of `source_rules:` in
  `.gatehouse.exs` does not open `defmodule MyApp`. An example inside prose
  passes, since the heredoc opens with the prose.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [config: 0, forbids: 4, re: 1]

  @impl true
  def rules, do: rules(config())

  @doc false
  def rules(config) do
    [
      forbids(
        "module_heredoc",
        Keyword.get(config, :lib, []),
        re(~r/("""|''')[ \t]*\n\s*defmodule MyApp/),
        "a heredoc holding a module is a template no parser or formatter reads; move it to a file under `priv/templates`"
      )
    ]
  end
end
