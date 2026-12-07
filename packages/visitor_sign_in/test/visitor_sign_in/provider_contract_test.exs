defmodule VisitorSignIn.ProviderContractTest do
  # protects: the contract suite refuses a provider that takes an answer twice, late or altered
  use VisitorSignIn.ProviderCase,
    async: true,
    provider: VisitorSignIn.Test.SignedProvider,
    ttl: 600

  alias VisitorSignIn.ProviderCase
  alias VisitorSignIn.Test.SignedProvider

  setup do
    {:ok, pid} = VisitorSignIn.Store.Memory.start_link()

    %{
      ctx: %{
        host: "a.example",
        secret: "host-secret",
        store: {VisitorSignIn.Store.Memory, pid},
        now: 1_800_000_000
      }
    }
  end

  def answer(%{ctx: ctx}), do: {SignedProvider.answer("visitor-1", ctx), ctx}

  test "a provider that takes an answer twice fails the suite", %{ctx: ctx} do
    replayable = Map.put(ctx, :replayable?, true)

    assert ProviderCase.violations(
             SignedProvider,
             fn -> {SignedProvider.answer("v", replayable), replayable} end,
             600
           ) == [:replay]

    assert ProviderCase.violations(SignedProvider, fn -> answer(%{ctx: ctx}) end, 600) == []
  end
end
