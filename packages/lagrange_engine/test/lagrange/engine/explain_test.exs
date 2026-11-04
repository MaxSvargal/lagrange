defmodule Lagrange.Engine.ExplainTest do
  @moduledoc "`engine/FR-470`: a pipeline the test kit compiles in the test env only is left unexplained."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Explain
  alias Lagrange.Engine.Pipeline.Info

  @tag subject: "Lagrange.Engine.Explain.pages/0#test-kit"
  test "a registered test kit pipeline that declares model options is not explained" do
    fixture = Lagrange.Engine.Test.FixtureProduct

    assert fixture in Lagrange.Engine.Pipelines.declared()
    assert Info.all_roles(fixture) != []
    refute Map.has_key?(Explain.pages(), fixture)
  end

  defmodule Resuming do
    use Lagrange.Engine.Flow

    roles do
      role(:shout, label: "Shout", not_implemented: "an explain probe")
    end

    model do
      role_options(:shout, prompt: [resumes_role_session: true])
    end

    pipeline do
      stage(:shout, next: :complete)
    end
  end

  @tag subject: "Lagrange.Engine.Explain.pipeline/1#missing-reader"
  test "an option the host left without a reader is named with its role" do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{readers: %{resumes_role_session: nil}})

    assert_raise ArgumentError,
                 ~r/`prompt.resumes_role_session` of role `shout` has no reader/,
                 fn -> Explain.pipeline(Resuming) end
  end
end
