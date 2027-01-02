# protects: a rolling migration can guard a new text enum without rejecting writes from the serving release
defmodule Lagrange.Platform.MigrationClassifierNewEnumCheckTest do
  use ExUnit.Case, async: true

  alias Lagrange.Platform.MigrationClassifier

  @add ~S|alter table(:plans) do add :mode, :text, null: false, default: "automatic" end|
  @check ~S|"mode" IN ('automatic', 'manual')|

  test "a default compatible with a new text enum makes its not-valid check additive" do
    for form <- ["up", "change"] do
      assert categories("#{@add}\n#{constraint()}", form) == [:additive, :additive]
    end
  end

  test "the check must follow an unconditional addition to the same table and schema" do
    assert categories(constraint()) == [:unclassifiable]
    assert categories("#{constraint()}\n#{@add}") == [:unclassifiable, :additive]

    for unrelated <- [
          String.replace(@add, ":plans", ":other_plans"),
          String.replace(@add, "table(:plans)", "table(:plans, prefix: \"archive\")"),
          String.replace(@add, "add :", "add_if_not_exists :"),
          String.replace(@add, ":mode,", ":another_mode,")
        ] do
      assert categories("#{unrelated}\n#{constraint()}") == [:additive, :unclassifiable],
             unrelated
    end

    prefixed =
      String.replace(constraint(), "validate: false", ~S|validate: false, prefix: "archive"|)

    assert categories("#{@add}\n#{prefixed}") == [:additive, :unclassifiable]

    prefixed_add = String.replace(@add, "table(:plans)", ~S|table(:plans, prefix: "archive")|)
    assert categories("#{prefixed_add}\n#{prefixed}") == [:additive, :unclassifiable]
  end

  test "the existing table requires a literal text default allowed by a not-valid check" do
    for unsupported <- [
          String.replace(@add, ~S|, default: "automatic"|, ""),
          String.replace(@add, ~S|"automatic"|, ~S|"unknown"|),
          String.replace(@add, ~S|"automatic"|, "1"),
          String.replace(@add, ~S|"automatic"|, ~S|fragment("'automatic'")|),
          String.replace(@add, ":text", ":integer")
        ] do
      assert categories("#{unsupported}\n#{constraint()}") == [:additive, :unclassifiable],
             unsupported
    end

    for option <- ["", ", validate: true", ", validate: validation_flag()"] do
      assert categories("#{@add}\n#{constraint(@check, option)}") == [:additive, :unclassifiable],
             option
    end
  end

  test "the check accepts only the new column and a list of literal values" do
    for check <- [
          ~S|"mode" IN ('automatic', another_column)|,
          ~S|"mode" IN ('automatic', lower('MANUAL'))|,
          ~S|"mode" IN ('automatic') AND "other_mode" IS NOT NULL|,
          ~S|"mode" IN ('automatic'); SELECT 1|,
          ~S|"mode" IN ('automatic') -- rest ignored|,
          ~S|"mode" IN ('auto' 'matic')|
        ] do
      assert categories("#{@add}\n#{constraint(check)}") == [:additive, :unclassifiable],
             check
    end
  end

  test "checks on a table created earlier retain their additive classification" do
    body = """
    create table(:plans) do
      add :mode, :text
    end

    #{constraint(~S|"mode" IS NOT NULL|, "")}
    """

    assert categories(body) == [:additive, :additive]
  end

  defp constraint(check \\ @check, option \\ ", validate: false") do
    "create constraint(:plans, :allowed_modes, check: #{inspect(check)}#{option})"
  end

  defp categories(body, form \\ "up") do
    source = """
    defmodule Fixture.Repo.Migrations.AddMode do
      use Ecto.Migration

      def #{form} do
        #{body}
      end
    end
    """

    assert {:ok, ops} = MigrationClassifier.classify(source)
    Enum.map(ops, & &1.category)
  end
end
