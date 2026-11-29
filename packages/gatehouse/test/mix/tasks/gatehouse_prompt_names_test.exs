# guards: platform/FR-213, a shipped prompt names only tasks and paths that exist
defmodule Mix.Tasks.Gatehouse.PromptNamesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.PromptNames

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks ~w(gatehouse.run test deps.get)

  defp project(root, files) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)

    for {rel, body} <- files do
      path = Path.join(root, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    root
  end

  defp described(root, opts \\ []) do
    root
    |> PromptNames.check(Keyword.put_new(opts, :tasks, @tasks))
    |> Enum.map(&Gatehouse.Finding.describe/1)
  end

  @tag scenario: "platform/FR-213/S1"
  test "a task no package defines and the root does not alias fails, named", %{tmp_dir: root} do
    project(root, %{
      "packages/kit/priv/schema.yaml" =>
        "instruction: |\n  Run `mix openspec.ash.verify` first.\n  Like Axonn, `mix openspec.ash.verify` checks it.\n"
    })

    assert [finding, mixed] = described(root)
    assert finding =~ "packages/kit/priv/schema.yaml:2: prompt_names:"
    assert finding =~ "`mix openspec.ash.verify`"
    assert mixed =~ "packages/kit/priv/schema.yaml:3:"
  end

  @tag scenario: "platform/FR-213/S2"
  test "a path that does not exist fails, named", %{tmp_dir: root} do
    project(root, %{
      "packages/engine/lib/engine/shipped/reader.md" =>
        "Read `docs/agents/no-such-file.md` before you answer.\n"
    })

    assert [finding] = described(root)
    assert finding =~ "packages/engine/lib/engine/shipped/reader.md:1:"
    assert finding =~ "`docs/agents/no-such-file.md` does not exist"
  end

  @tag scenario: "platform/FR-213/S3"
  test "real tasks, product aliases, existing paths and product lines pass", %{tmp_dir: root} do
    project(root, %{
      "docs/agents/gates.md" => "# Gates\n",
      "packages/kit/lib/kit.ex" => "",
      "packages/kit/usage-rules.md" => """
      Run `mix gatehouse.run precommit`, then `mix precommit`; see
      `docs/agents/gates.md` and `packages/kit/lib/kit.ex`.

          mix deps.get
          mix of words at the start of a prose line

      Axonn: run `mix openspec.ash.verify` there.
      - In RESHER, `mix resher.seed` loads the demo.
      Each `mix kit.gen.*` task writes once; `openspec/specs/MY_CAPABILITY/spec.md`.
      """
    })

    assert described(root, products: ~w(Axonn RESHER)) == []
  end

  @tag subject: "Gatehouse.PromptNames.check/2/product-name-mid-line-still-checked"
  test "a line that names a product past its start is still checked", %{tmp_dir: root} do
    project(root, %{
      "packages/kit/usage-rules.md" => "Like Axonn, run `mix openspec.hygiene`.\n"
    })

    assert [finding] = described(root, products: ~w(Axonn))
    assert finding =~ "`mix openspec.hygiene`"
  end

  @tag subject: "Gatehouse.PromptNames.check/2/no-products-skips-no-line"
  test "with no products declared, a line that starts with a name is checked", %{
    tmp_dir: root
  } do
    project(root, %{"packages/kit/usage-rules.md" => "Axonn: run `mix openspec.hygiene`.\n"})

    assert [finding] = described(root)
    assert finding =~ "`mix openspec.hygiene`"
  end

  @tag subject: "Gatehouse.PromptNames.check/2/allow-needs-a-reason"
  test "an allowed name passes, and an allow entry without a reason allows nothing", %{
    tmp_dir: root
  } do
    project(root, %{"packages/kit/usage-rules.md" => "Run `mix lagrange.loop mcp`.\n"})

    assert described(root, allow: [{"lagrange.loop", "ships with the coding loop"}]) == []

    assert [entry, name] = described(root, allow: [{"lagrange.loop", " "}])
    assert entry =~ ".gatehouse.exs: prompt_names: allow entry"
    assert name =~ "`mix lagrange.loop`"
  end
end
