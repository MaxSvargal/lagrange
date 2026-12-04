defmodule Lagrange.Resource.PubSubTopicsTest do
  @moduledoc """
  `platform/FR-340`: a publication of an isolated resource that names no
  tenant, and a topic function with no tenant argument, are reported with
  file, line, module and topic, and pass only with a row in the allowance.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Resource.PubSub.Check

  defp resource(parts, extra \\ "") do
    """
    defmodule Shop.Document do
      use Ash.Resource, notifiers: [Ash.Notifier.PubSub]
    #{extra}
      pub_sub do
        module(ShopWeb.Endpoint)
        prefix("documents")
        publish(:post, #{parts})
      end
    end
    """
  end

  @file_name "lib/shop/document.ex"

  @tag scenario: "platform/FR-340/S1"
  test "a publication with no tenant is reported" do
    assert [finding] = Check.scan_topics([{@file_name, resource(~s(["documents", :id]))}])

    assert %{file: @file_name, line: 7, module: "Shop.Document", kind: :publication} = finding
    assert finding.topic =~ ~s(["documents", :id])

    assert {:error, [line]} = Check.check_topics([finding], MapSet.new())
    assert line =~ "#{@file_name}:7"
    assert line =~ "names no tenant"
    assert :ok = Check.check_topics([finding], MapSet.new([{@file_name, "Shop.Document"}]))
    assert {:error, [stale]} = Check.check_topics([], MapSet.new([{@file_name, "Shop.Document"}]))
    assert stale =~ "no longer found"
  end

  @tag scenario: "platform/FR-340/S2"
  test "a publication that names the tenant passes" do
    assert [] = Check.scan_topics([{@file_name, resource("[:tenant_id, :id]")}])
  end

  @tag subject: "platform/FR-340/the-key-of-tenant-content-is-the-tenant-and"
  test "the key of tenant_content is the tenant, and isolated?(false) exempts" do
    keyed = resource("[:owner_ref, :id]", "  tenant_content do\n    key(:owner_ref)\n  end\n")
    assert [] = Check.scan_topics([{@file_name, keyed}])

    assert [%{kind: :publication}] =
             Check.scan_topics([
               {@file_name,
                resource("[:tenant_id, :id]", "  tenant_content do\n    key(:owner_ref)\n  end\n")}
             ])

    open = resource("[:id]", "  isolated?(false)\n")
    assert [] = Check.scan_topics([{@file_name, open}])
  end

  @tag scenario: "platform/FR-340/S3"
  test "a topic function with no tenant is reported, and a row with a reason silences it" do
    source = """
    defmodule Shop.Batch do
      def topic(project_id), do: "images:" <> project_id
      def sent_topic(tenant_id, project_id), do: "sent:\#{tenant_id}:\#{project_id}"
      def run_topic(%Shop.Run{} = run), do: run.id
      def other_topic(project_id, run) when is_binary(project_id), do: run
      def helper(project_id), do: project_id
    end
    """

    assert [finding] = Check.scan_topics([{"lib/shop/batch.ex", source}])
    assert %{line: 2, module: "Shop.Batch", kind: :function, topic: "topic(project_id)"} = finding

    assert {:error, [line]} = Check.check_topics([finding], MapSet.new())
    assert line =~ "lib/shop/batch.ex:2"
    assert line =~ "takes no tenant"
    assert :ok = Check.check_topics([finding], MapSet.new([{"lib/shop/batch.ex", "Shop.Batch"}]))
  end
end
