defmodule Lagrange.ModelAccess.CliInvokeOptsTest do
  @moduledoc """
  `Lagrange.ModelAccess.Cli.Invoke.opts/2`, the one place a launch's env
  is filled.

  For any caller env and any platform sources, `nil` and `""` values
  included: the caller's names win, no `nil` or `""` reaches the port, and no
  name appears twice.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a launch env puts caller names first, with no blanks or repeats
  use ExUnitProperties

  alias Lagrange.ModelAccess.Cli.Invoke

  @names ~w(CLAUDE_CODE_OAUTH_TOKEN ANTHROPIC_API_KEY MAX_THINKING_TOKENS HTTPS_PROXY OTHER)

  defp value, do: one_of([constant(nil), constant(""), string(:alphanumeric, min_length: 1)])
  defp pairs, do: list_of(tuple({member_of(@names), value()}), max_length: 6)

  @tag subject: "Lagrange.ModelAccess.Cli.Invoke/caller-wins-nothing-blank-forwarded"
  property "the caller wins, nothing blank is forwarded, and no name repeats" do
    check all(
            caller <- pairs(),
            operator <- pairs(),
            ambient <- pairs(),
            build <- pairs(),
            thinking <- member_of([nil, :off])
          ) do
      opts = if thinking, do: [env: caller, thinking: thinking], else: [env: caller]

      env =
        Keyword.fetch!(
          Invoke.opts(opts, operator: operator, ambient: ambient, build: build),
          :env
        )

      names = Enum.map(env, &elem(&1, 0))

      assert names == Enum.uniq(names)
      refute Enum.any?(env, fn {_name, value} -> value in [nil, ""] end)

      # The caller's last non-blank value for a name is the one launched.
      for {name, value} <- Enum.reverse(caller),
          value not in [nil, ""],
          not (thinking == :off and name == "MAX_THINKING_TOKENS") do
        assert List.keyfind(env, name, 0) == {name, last(caller, name)}
      end

      # A name the caller left open takes the first source that has it.
      for {name, value} <- operator ++ ambient ++ build,
          value not in [nil, ""],
          not Enum.any?(caller, fn {n, v} -> n == name and v not in [nil, ""] end),
          not (thinking == :off and name == "MAX_THINKING_TOKENS") do
        first =
          Enum.find(operator ++ ambient ++ build, fn {n, v} ->
            n == name and v not in [nil, ""]
          end)

        assert List.keyfind(env, name, 0) == first
      end

      if thinking == :off do
        assert List.keyfind(env, "MAX_THINKING_TOKENS", 0) == {"MAX_THINKING_TOKENS", "0"}
      end
    end
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Invoke/thinking-off-popped-pinned-last"
  test "thinking: :off is popped, pinned last in the caller's env, and over its value" do
    opts =
      Invoke.opts([env: [{"MAX_THINKING_TOKENS", "16000"}, {"HTTPS_PROXY", "p"}], thinking: :off],
        operator: [{"CLAUDE_CODE_OAUTH_TOKEN", "t"}]
      )

    refute Keyword.has_key?(opts, :thinking)

    assert opts[:env] == [
             {"HTTPS_PROXY", "p"},
             {"MAX_THINKING_TOKENS", "0"},
             {"CLAUDE_CODE_OAUTH_TOKEN", "t"}
           ]
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Invoke/injected-credential-names-credential-names"
  property "the injected credential names are the credential names the launch env carries" do
    check all(
            caller <- pairs(),
            operator <- pairs(),
            ambient <- pairs(),
            build <- pairs()
          ) do
      sources = [operator: operator, ambient: ambient, build: build]
      opts = [env: caller]

      launched =
        opts
        |> Invoke.opts(sources)
        |> Keyword.fetch!(:env)
        |> Enum.map(&elem(&1, 0))
        |> Enum.filter(&(&1 == "CLAUDE_CODE_OAUTH_TOKEN"))

      assert Enum.sort(Invoke.injected_credentials(opts, sources)) == Enum.sort(launched)
    end
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Invoke/dev-ambient-credential-set-forwarded"
  test "a dev ambient credential set to \"\" is not forwarded" do
    assert Invoke.opts([], ambient: [{"CLAUDE_CODE_OAUTH_TOKEN", ""}])[:env] == []
  end

  defp last(caller, name) do
    caller
    |> Enum.filter(fn {n, v} -> n == name and v not in [nil, ""] end)
    |> List.last()
    |> elem(1)
  end
end
