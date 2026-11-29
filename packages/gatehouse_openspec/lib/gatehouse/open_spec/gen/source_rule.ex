defmodule Gatehouse.OpenSpec.Gen.SourceRule do
  @moduledoc """
  A source rule (`mix lagrange.gen.source_rule`): the `Gatehouse.SourceRules`
  module with one `forbids` rule and its sources, a test file with a
  fixture tree whose finding is asserted, red until the pattern and the
  message are written.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Gen

  @doc false
  def plan(name, opts) do
    key = Gen.snake(name)
    mod = Gen.camel(name)

    with {:ok, [id]} <- Gen.ids("verification", 1, opts) do
      {:ok,
       %{
         files: [
           {"packages/gatehouse/lib/gatehouse/source_rules/#{key}.ex", rule(key, mod, id)},
           {"packages/gatehouse/test/gatehouse/source_rules/#{key}_test.exs", test(key, mod, id)}
         ],
         left: [
           "source_rules/#{key}.ex: the pattern in code(re(...)) and the message, and the real sources",
           "the test: the fixture file whose line must be named, and a clean file that must not",
           "add `#{key}: [sources: [...]]` under source_rules in .gatehouse.exs if the default does not fit",
           "write requirement #{id} in your change spec and key it in contract.yaml",
           "list the module where source rules are registered (see usage-rules.md)"
         ],
         spec:
           spec(
             opts,
             "verification",
             Gen.requirement(
               id,
               "a #{key} is named",
               "The gate SHALL name each `TODO` in the scanned sources."
             )
           )
       }, [id]}
    end
  end

  defp spec(opts, cap, block) do
    if opts[:change], do: {"openspec/changes/#{opts[:change]}/specs/#{cap}/spec.md", block}
  end

  defp rule(key, mod, id) do
    """
    defmodule Gatehouse.SourceRules.#{mod} do
      @moduledoc \"\"\"
      TODO: what the code must not hold (`#{id}`). `source_rules:
      [#{key}: [sources:]]` names the globs scanned.
      \"\"\"
      @moduledoc tier: :public

      @behaviour Gatehouse.SourceRules

      import Gatehouse.SourceRules

      @impl true
      def rules, do: rules(config())

      defp rules(config) do
        [
          forbids(
            "#{key}",
            config |> Keyword.get(:#{key}, []) |> Keyword.get(:sources, ["lib/**/*.ex"]),
            code(re(~r/TODO_PATTERN/)),
            "TODO: what to write instead"
          )
        ]
      end
    end
    """
  end

  defp test(key, mod, id) do
    """
    defmodule Gatehouse.SourceRules.#{mod}Test do
      use ExUnit.Case, async: true

      alias Gatehouse.SourceRules

      @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

      defp put(dir, rel, body) do
        path = Path.join(dir, rel)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, body)
      end

      defp findings(dir),
        do: SourceRules.findings([SourceRules.#{mod}], dir, "#{key}", config_root: dir)

      @tag scenario: "#{id}/S1"
      test "a line holding the pattern is named", %{tmp_dir: dir} do
        put(dir, ".gatehouse.exs", ~s([source_rules: [#{key}: [sources: ["lib/**/*.ex"]]]]))
        put(dir, "lib/bad.ex", "TODO: a line the rule must name\\n")
        put(dir, "lib/good.ex", "TODO: a line the rule must pass\\n")

        flunk("body not written: #{id}/S1 " <> inspect(findings(dir)))
      end
    end
    """
  end
end
