defmodule Gatehouse.SourceRules.Declared do
  @moduledoc """
  The source text rules a project declares as data, each a check a test once
  made by reading the tree (`testing/FR-1625`). `source_rules: [declared:]`
  in `.gatehouse.exs` names the file, relative to the project root, whose
  evaluation lists `{name, opts}` rows:

    * `in:` the globs scanned;
    * `match:` a regex; a file's first line it matches is the finding;
    * `only:` the files that may match (none by default), and `exact: true`
      names one of them that no longer matches;
    * `when:` a regex the whole file must also match, `unless:` one that
      exempts it;
    * `code: true` matches the code only: the leading heredoc and the comment
      lines blank;
    * `all: true` scans the paths the section's `exclude:` leaves out too;
    * `message:` the finding's text, naming the requirement it keeps.

  The `:source_rules` step runs every row over the tree it lists once, on
  every gate whatever the diff.
  """
  @moduledoc tier: :extension

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules,
    only: [code: 1, config: 0, config_path: 1, lines: 4, listed: 3, re: 1, rule: 2]

  @keys [
    :in,
    :match,
    :message,
    only: [],
    when: nil,
    unless: nil,
    code: false,
    exact: false,
    all: false
  ]

  @impl true
  def rules do
    for {name, opts} <- declared(config()[:declared]), do: row(to_string(name), opts)
  end

  defp declared(nil), do: []

  defp declared(path) do
    {rows, _binding} = Code.eval_file(config_path(path))
    rows
  end

  @doc "The rule the row `opts` declares under `name`."
  def row(name, opts) do
    opts = Keyword.validate!(opts, @keys)
    matcher = matcher(opts)
    allowed = opts[:only]
    key = {name, key(opts)}

    rule(name, fn root ->
      matched =
        for rel <- listed(root, opts[:in], excluded: opts[:all]),
            [line | _] <- [lines(root, rel, key, matcher)],
            do: {rel, line}

      strays = for {rel, line} <- matched, rel not in allowed, do: {rel, line, opts[:message]}
      names = Enum.map(matched, &elem(&1, 0))

      stale =
        for rel <- allowed,
            opts[:exact],
            rel not in names,
            do: {rel, nil, "permitted, but no longer matches: " <> opts[:message]}

      for {file, line, message} <- strays ++ stale,
          do: %{file: file, line: line, message: message}
    end)
  end

  @doc """
  The findings of the row `name` of the rows file at `path` over `root`: how a
  test proves a row over fixture files.
  """
  def findings(root, path, name) do
    {rows, _binding} = Code.eval_file(path)
    row(to_string(name), Keyword.fetch!(rows, name)).check.(root)
  end

  # The row as plain terms: a compiled regex differs per evaluation of the
  # rows file, so it would key no cached scan of a file twice.
  defp key(opts) do
    for {k, v} <- opts, do: {k, if(is_struct(v, Regex), do: {v.source, v.opts}, else: v)}
  end

  defp matcher(opts) do
    lines = if opts[:code], do: code(re(opts[:match])), else: re(opts[:match])

    fn source ->
      if holds?(opts[:when], source, true) and not holds?(opts[:unless], source, false),
        do: lines.(source),
        else: []
    end
  end

  defp holds?(nil, _source, default), do: default
  defp holds?(regex, source, _default), do: Regex.match?(regex, source)
end
