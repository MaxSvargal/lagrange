defmodule Gatehouse.OpenSpec.AshVerifyUntouchedTest.Shelf.Book do
  @moduledoc false
  use Ash.Resource, domain: Gatehouse.OpenSpec.AshVerifyUntouchedTest.Shelf

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyUntouchedTest.Shelf do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Gatehouse.OpenSpec.AshVerifyUntouchedTest.Shelf.Book)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifyUntouchedTest do
  # protects: verification/FR-1309, a change the diff from the base does not
  # touch and the host cannot grade for a missing capability is a warning and
  # exit 0; a touched change, an unknown capability or no base keep exit 3.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Gatehouse.OpenSpec.AshVerify
  alias Gatehouse.OpenSpec.AshVerifyUntouchedTest.Shelf
  alias Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp contract(module, requires),
    do: """
    version: 1
    requires: [#{requires}]
    resources:
      - module: #{inspect(module)}
        attributes:
          - name: title
    scenarios:
      - id: fixture-shop/FR-1/S1
        test: contract/book_test.exs
    """

  # A git product whose change `shelf` requires `requires` under a probe
  # answering `false` for `chrome`, committed on `main`, then the files
  # `touched` written on top.
  defp product(tmp, touched, opts \\ []) do
    module = Keyword.get(opts, :module, Shelf.Book)
    domains = Keyword.get(opts, :domains, [Shelf])
    TreeFixture.git_init(tmp)

    TreeFixture.config(tmp,
      ash_verify: [domains: domains, capabilities: %{"chrome" => false}]
    )

    TreeFixture.change(tmp, "shelf", %{
      "contract.yaml" => contract(module, Keyword.get(opts, :requires, "chrome")),
      "contract/book_test.exs" => ""
    })

    TreeFixture.put(tmp, "lib/other.ex", "# other\n")
    for {path, body} <- Keyword.get(opts, :committed, []), do: TreeFixture.put(tmp, path, body)
    TreeFixture.commit(tmp, "base")
    for path <- touched, do: TreeFixture.put(tmp, path, "# touched\n")
    tmp
  end

  defp grade(root, opts),
    do: AshVerify.grade("shelf", AshVerify.settings(root), [runner: &no_run/2] ++ opts)

  defp no_run(_args, _opts), do: flunk("no scenario runs without chrome")

  @tag scenario: "verification/FR-1309/S1"
  test "an untouched change that needs a browser warns and exits 0", %{tmp_dir: tmp} do
    root = product(tmp, ["lib/other.ex"])

    assert {%{"untouched_warning" => warning}, 0} = grade(root, base: "main")

    assert warning ==
             "warning: shelf cannot be graded here, missing: chrome; the diff does not touch it"

    Gatehouse.Config.put_override(:root, root)
    on_exit(fn -> Gatehouse.Config.delete_override(:root) end)

    out =
      capture_io(fn ->
        Mix.Tasks.Gatehouse.Openspec.AshVerify.run(["shelf", "--base", "main"])
      end)

    assert [^warning] = String.split(out, "\n", trim: true)
  end

  @tag scenario: "verification/FR-1309/S2"
  test "a touched change still cannot be graded", %{tmp_dir: tmp} do
    root = product(tmp, ["openspec/changes/shelf/notes.md"])

    assert {%{"missing_capabilities" => ["chrome"]} = result, 3} = grade(root, base: "main")
    refute Map.has_key?(result, "untouched_warning")
  end

  @tag scenario: "verification/FR-1309/S3"
  test "a touched resource source still cannot be graded", %{tmp_dir: tmp} do
    source = Path.join(tmp, "lib/shelf_s3.ex")

    body = """
    defmodule Gatehouse.OpenSpec.AshVerifyUntouchedTest.S3.Book do
      use Ash.Resource, domain: Gatehouse.OpenSpec.AshVerifyUntouchedTest.S3
      attributes do
        uuid_primary_key(:id)
        attribute(:title, :string, public?: true)
      end
    end

    defmodule Gatehouse.OpenSpec.AshVerifyUntouchedTest.S3 do
      use Ash.Domain, validate_config_inclusion?: false
      resources do
        resource(Gatehouse.OpenSpec.AshVerifyUntouchedTest.S3.Book)
      end
    end
    """

    File.mkdir_p!(Path.dirname(source))
    Code.compile_string(body, source)
    s3 = Gatehouse.OpenSpec.AshVerifyUntouchedTest.S3

    root =
      product(tmp, ["lib/shelf_s3.ex"],
        module: Module.concat(s3, Book),
        domains: [s3],
        committed: [{"lib/shelf_s3.ex", body}]
      )

    assert {%{"missing_capabilities" => ["chrome"]}, 3} = grade(root, base: "main")
  end

  @tag scenario: "verification/FR-1309/S4"
  test "an unknown capability is never a warning", %{tmp_dir: tmp} do
    root = product(tmp, ["lib/other.ex"], requires: "quantum-annealer")

    assert {%{"unknown_capabilities" => ["quantum-annealer"]}, 3} = grade(root, base: "main")
  end

  @tag scenario: "verification/FR-1309/S5"
  test "no base keeps today's exit", %{tmp_dir: tmp} do
    root = product(tmp, ["lib/other.ex"])

    assert {%{"missing_capabilities" => ["chrome"]}, 3} = grade(root, [])
  end
end
