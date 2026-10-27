defmodule Lagrange.Engine.ClientErrorTest do
  @moduledoc """
  `Lagrange.Engine.ClientError`: a
  repeat adds to its row, the fingerprint groups by what an error is and not
  by the numbers in it, and a tenant cannot read the telemetry about itself.
  """
  # guards: agents/FR-248, agents/FR-249: ownership, bounds and grouping of a browser error
  use Lagrange.Engine.Test.DataCase, async: true
  use ExUnitProperties

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.Engine.ClientError
  alias Lagrange.Engine.ClientError.ReportShape
  alias Lagrange.Engine.Test.Generators

  defp scope do
    {tenant, _admin_scope} = Generators.Tenancy.tenant_with_scope()
    scope = scope_for(tenant, :normal_actor)
    {tenant, scope}
  end

  defp report!(scope, overrides \\ %{}) do
    %{
      source: :preview,
      message: "TypeError: x is undefined",
      stack: "TypeError: x is undefined\n    at draw (https://f.test/app.js:10:5)",
      page_url: "https://f.test/",
      count: 1,
      dropped: 0
    }
    |> Map.merge(Map.new(overrides))
    |> Lagrange.Engine.report_client_error!(scope: scope)
  end

  defp rows(tenant), do: Ash.read!(ClientError, tenant: tenant.id, authorize?: false)

  @tag subject: "Lagrange.Engine/repeat-same-window-adds-counts"
  test "a repeat in the same window adds its counts to the one row" do
    {tenant, scope} = scope()

    report!(scope, count: 3, dropped: 1)
    report!(scope, count: 17, dropped: 40, message: "TypeError: x is undefined")

    assert [row] = rows(tenant)
    assert row.count == 20
    assert row.dropped_count == 41
    assert DateTime.compare(row.last_seen_at, row.first_seen_at) in [:gt, :eq]
  end

  @tag subject: "Lagrange.Engine/another-url-another-row"
  test "another url is another row" do
    {tenant, scope} = scope()

    report!(scope)
    report!(scope, page_url: "https://f.test/pricing")

    assert length(rows(tenant)) == 2
  end

  @tag subject: "Lagrange.Engine/tenant-cannot-read-errors-recorded"
  test "a tenant cannot read the errors recorded about it" do
    {_tenant, scope} = scope()
    report!(scope)

    assert {:error, %Ash.Error.Forbidden{}} = Lagrange.Engine.list_client_errors(scope: scope)
  end

  @tag subject: "Lagrange.Engine.ClientError/report-under-one-tenant-s"
  test "a report under one tenant's scope cannot land in another's" do
    {_tenant, scope} = scope()
    {other, _other_scope} = scope()

    assert {:error, %Ash.Error.Forbidden{}} =
             ClientError
             |> Ash.Changeset.for_create(
               :report,
               %{source: :studio, message: "m", page_url: "u", count: 1, dropped: 0},
               scope: scope,
               tenant: other.id
             )
             |> Ash.create()
  end

  describe "the fingerprint (oracle)" do
    @tag subject: "Lagrange.Engine.ClientError.ReportShape/messages-differ-only-their-numbers"
    property "messages that differ only in their numbers share one" do
      check all(
              words <- list_of(string(?a..?z, min_length: 1), min_length: 1, max_length: 6),
              a <- list_of(integer(0..999_999), length: length(words)),
              b <- list_of(integer(0..999_999), length: length(words))
            ) do
        message = fn numbers ->
          words |> Enum.zip(numbers) |> Enum.map_join(" ", fn {w, n} -> "#{w} #{n}" end)
        end

        assert ReportShape.fingerprint(:preview, message.(a), nil) ==
                 ReportShape.fingerprint(:preview, message.(b), nil)
      end
    end

    @tag subject: "Lagrange.Engine.ClientError.ReportShape/messages-differ-word-do-not"
    property "messages that differ in a word do not" do
      check all(
              words <- list_of(string(?a..?z, min_length: 1), min_length: 1, max_length: 6),
              extra <- string(?a..?z, min_length: 1)
            ) do
        one = Enum.join(words, " ")
        other = one <> " " <> extra

        refute ReportShape.fingerprint(:preview, one, nil) ==
                 ReportShape.fingerprint(:preview, other, nil)
      end
    end

    @tag subject: "Lagrange.Engine.ClientError.ReportShape/column-top-frame-does-not"
    test "the column of the top frame does not split a group, its line does" do
      at = fn line, column ->
        "Error: boom\n    at draw (https://f.test/app.js:#{line}:#{column})"
      end

      assert ReportShape.fingerprint(:preview, "boom", at.(10, 5)) ==
               ReportShape.fingerprint(:preview, "boom", at.(10, 99))

      refute ReportShape.fingerprint(:preview, "boom", at.(10, 5)) ==
               ReportShape.fingerprint(:preview, "boom", at.(11, 5))
    end

    @tag subject: "Lagrange.Engine.ClientError.ReportShape/source-part-group"
    test "the source is part of the group" do
      refute ReportShape.fingerprint(:preview, "boom", nil) ==
               ReportShape.fingerprint(:studio, "boom", nil)
    end
  end

  @tag subject: "Lagrange.Engine.ClientError.ReportShape/cut-never-splits-character"
  test "a cut never splits a character" do
    {value, true} = ReportShape.bound(String.duplicate("é", 10), 5)
    assert String.valid?(value)
    assert byte_size(value) <= 5
  end
end
