defmodule Gatehouse.SourceRules.OutsideCalls do
  @moduledoc """
  Every outside call goes through the project's HTTP seam or a listed
  exception (`agents/FR-318/S3`). `source_rules:` in `.gatehouse.exs` names
  the `lib:` globs scanned, `http: {module, file}` for the seam, and the
  `seams:` file whose `req_through_http` row lists the exceptions; without
  `http:` the rules check nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @impl true
  def rules, do: rules(config())

  @doc "The rules over the `source_rules:` section `config`."
  def rules(config) do
    case config[:http] do
      {module, file} -> http_rules(config, inspect(module), file)
      nil -> []
    end
  end

  defp http_rules(config, http, file) do
    calls_req =
      ast(fn
        {{:., _, [{:__aliases__, _, [:Req | _]}, fun]}, _, _} when is_atom(fun) -> true
        _node -> false
      end)

    [
      only_in(
        "req_through_http",
        Keyword.get(config, :lib, []),
        calls_req,
        seam(config, "req_through_http"),
        "calls Req outside #{http}; go through #{http} or list the exception"
      ),
      requires("http_calls_req", file, calls_req, "#{http} does not call Req")
    ]
  end
end
