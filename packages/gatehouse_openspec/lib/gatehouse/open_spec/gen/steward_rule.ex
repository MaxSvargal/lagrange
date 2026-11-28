defmodule Gatehouse.OpenSpec.Gen.StewardRule do
  @moduledoc """
  A steward policy entry (`mix lagrange.gen.steward_rule`): the entry
  literal for `priv/steward.example.exs` with its trigger, written to a
  fragment file, and a test that parses the policy with the entry, matches a
  stream row and fails until the expected action is written.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Gen

  @doc false
  def plan(name, opts) do
    key = Gen.snake(name)
    action = opts[:action] || "rerun"

    with {:ok, [id]} <- Gen.ids("coding-loop", 1, opts) do
      {:ok,
       %{
         files: [
           {"packages/lagrange_loop/priv/steward_entries/#{key}.exs", entry(key, action)},
           {"packages/lagrange_loop/test/lagrange/loop/steward_rule_#{key}_test.exs",
            test(key, action, id)}
         ],
         left: [
           "steward_entries/#{key}.exs: the repo, the trigger fields and the limits; then move the entry into the allow list of priv/steward.example.exs (and the host's policy, by the owner)",
           "the test: the stream row that must match and one that must not",
           "the fixed deny list still holds whatever the entry allows (coding-loop/FR-368)",
           "write requirement #{id} in your change spec and key it in contract.yaml"
         ],
         spec:
           if(opts[:change],
             do:
               {"openspec/changes/#{opts[:change]}/specs/coding-loop/spec.md",
                Gen.requirement(
                  id,
                  "the steward #{action}s on #{key}",
                  "The steward SHALL #{action} on a row that matches `#{key}`."
                )}
           )
       }, [id]}
    end
  end

  defp entry(key, action) do
    """
    [
      id: "#{String.replace(key, "_", "-")}",
      action: :#{action},
      repo: "lagrange",
      trigger: [row: "TODO"]
    ]
    """
  end

  defp test(key, action, id) do
    """
    defmodule Lagrange.Loop.StewardRule#{Gen.camel(key)}Test do
      use ExUnit.Case, async: true

      alias Lagrange.Loop.Steward.Policy

      @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

      @tag scenario: "#{id}/S1"
      test "a matching row is allowed the #{action}", %{tmp_dir: dir} do
        path = Path.join(dir, "steward.exs")
        File.write!(path, "[allow: [" <> File.read!("priv/steward_entries/#{key}.exs") <> "]]")

        assert {:ok, policy} = Policy.read(path)
        row = %{"row" => "TODO"}
        assert [%{action: :#{action}}] = Policy.matching(policy, "lagrange", row)
        flunk("body not written: #{id}/S1")
      end
    end
    """
  end
end
