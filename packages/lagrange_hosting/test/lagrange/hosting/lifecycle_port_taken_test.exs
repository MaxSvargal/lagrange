defmodule Lagrange.Hosting.LifecyclePortTakenTest do
  @moduledoc """
  A start refused because the engine's published port is taken is told
  apart from every other start failure, so only that one is retried.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Lifecycle

  test "a rootless engine's bind refusal is a taken port" do
    output =
      "Error response from daemon: driver failed programming external connectivity: " <>
        "RootlessKit PortManager.AddPort(): listen tcp4 127.0.0.1:35052: bind: address already in use\n"

    assert Lifecycle.port_taken?({:docker_error, 125, output})
  end

  test "other engine errors and other reasons are not" do
    refute Lifecycle.port_taken?({:docker_error, 1, "No such container: sbx-1"})
    refute Lifecycle.port_taken?({:docker_error, 125, nil})
    refute Lifecycle.port_taken?(:timeout)
  end
end
