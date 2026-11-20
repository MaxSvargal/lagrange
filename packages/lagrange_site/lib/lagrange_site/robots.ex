defmodule LagrangeSite.Robots do
  @moduledoc """
  Whether a site has asked not to be fetched from, evaluated before the page is.

  A disallowed path and a path this platform must not reach are both
  refusals that call for opposite responses: a `robots.txt` refusal means
  this candidate is not usable, try the next one; an address refusal means
  the search returned something pointed at our own network, which discovery
  must not simply step over.

  `robots.txt` is fetched through the same policy as the page
  (`LagrangeSite.Fetch`), with no shortcut -- it is a request to a
  host chosen by a search engine, exactly as untrusted as the page.

  A site with no `robots.txt` (a 404, or a body that parses to no rules) has
  asked for nothing, and is allowed. A site whose `robots.txt` could not be
  reached is different: that failure is propagated as the fetch's own
  refusal, since treating it as permission would make the check disappear
  exactly when the network is unreliable.
  """
  @moduledoc tier: :public

  alias LagrangeSite.Fetch

  @type refusal :: %{kind: :robots_disallowed, url: String.t(), rule: String.t()}

  @doc """
  The user-agent token this platform matches itself against, so a site can
  exclude it by name: `config :lagrange_site, :robots_agent`.
  """
  @spec agent() :: String.t()
  def agent,
    do: Keyword.get(Application.get_all_env(:lagrange_site), :robots_agent, "lagrange-reference")

  @doc """
  `:ok` when the site permits fetching `url`, or a refusal naming which rule
  forbade it.
  """
  @spec allows?(String.t(), keyword()) :: :ok | {:error, refusal() | Fetch.refusal()}
  def allows?(url, opts \\ []) when is_binary(url) do
    uri = URI.parse(url)
    path = path_of(uri)

    case Fetch.get(robots_url(uri), opts) do
      {:ok, %{status: status, body: body}} when status >= 200 and status < 300 ->
        evaluate(body, path, url)

      # Anything that is not a served robots file is an absence of rules. A 404
      # is the common case and a 5xx is the site failing to answer a question
      # nobody has to ask.
      {:ok, _response} ->
        :ok

      {:error, refusal} ->
        {:error, refusal}
    end
  end

  defp robots_url(%URI{scheme: scheme, host: host, port: port}) do
    URI.to_string(%URI{scheme: scheme, host: host, port: port, path: "/robots.txt"})
  end

  defp path_of(%URI{path: nil}), do: "/"
  defp path_of(%URI{path: ""}), do: "/"
  defp path_of(%URI{path: path}), do: path

  defp evaluate(body, path, url) do
    rules = body |> parse() |> applicable()

    # Longest match wins, and `Allow` wins a tie. That is the rule every
    # major crawler follows, and getting it backwards would make a site's
    # narrow carve-out read as a broad prohibition.
    case Enum.max_by(matching(rules, path), &rule_weight/1, fn -> nil end) do
      {:disallow, rule} -> {:error, %{kind: :robots_disallowed, url: url, rule: rule}}
      _ -> :ok
    end
  end

  defp rule_weight({verdict, rule}) do
    {String.length(rule), if(verdict == :allow, do: 1, else: 0)}
  end

  defp matching(rules, path) do
    Enum.filter(rules, fn {_verdict, rule} -> rule == "" or String.starts_with?(path, rule) end)
  end

  # Groups keyed by user-agent, in file order. A line outside any group is
  # ignored rather than applied to everything -- applying it would let a stray
  # `Disallow: /` above the first `User-agent` lock out every crawler, which is
  # not what such a file means.
  defp parse(body) do
    body
    |> String.replace_invalid()
    |> String.split(~r/\R/u)
    |> Enum.map(&strip_comment/1)
    |> Enum.reduce({[], []}, &fold_line/2)
    |> elem(0)
    |> Enum.reverse()
  end

  defp strip_comment(line) do
    line |> String.split("#", parts: 2) |> List.first() |> String.trim()
  end

  defp fold_line(line, {groups, agents}) do
    case String.split(line, ":", parts: 2) do
      [field, value] ->
        fold_field(String.downcase(String.trim(field)), String.trim(value), groups, agents)

      _ ->
        {groups, agents}
    end
  end

  defp fold_field("user-agent", value, groups, agents) do
    # Consecutive `User-agent` lines share one group of rules.
    {groups, [String.downcase(value) | agents]}
  end

  defp fold_field("disallow", value, groups, agents),
    do: {add_rule(groups, agents, :disallow, value), []}

  defp fold_field("allow", value, groups, agents),
    do: {add_rule(groups, agents, :allow, value), []}

  defp fold_field(_other, _value, groups, agents), do: {groups, agents}

  # `Disallow:` with an empty value means "nothing is disallowed", not
  # "everything is". It is recorded as an `:allow` of the whole site so the
  # longest-match rule above cannot read it as a prohibition of length zero.
  defp add_rule(groups, agents, :disallow, "") do
    add_rule(groups, agents, :allow, "/")
  end

  defp add_rule(groups, [], verdict, value) do
    case groups do
      [{last_agents, rules} | rest] -> [{last_agents, [{verdict, value} | rules]} | rest]
      [] -> []
    end
  end

  defp add_rule(groups, agents, verdict, value) do
    [{agents, [{verdict, value}]} | groups]
  end

  # This platform's own name first; `*` only when the file says nothing about
  # it. A site that named this crawler meant that group and not the fallback.
  defp applicable(groups) do
    agent = agent()
    named = Enum.filter(groups, fn {agents, _} -> agent in agents end)
    wildcard = Enum.filter(groups, fn {agents, _} -> "*" in agents end)

    case named do
      [] -> flatten(wildcard)
      found -> flatten(found)
    end
  end

  defp flatten(groups), do: Enum.flat_map(groups, fn {_agents, rules} -> Enum.reverse(rules) end)
end
