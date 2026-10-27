defmodule Lagrange.Platform.Ports.Unhosted do
  @moduledoc """
  The `Lagrange.Platform.Ports.Hosting` of a product that hosts nothing
  (`platform/FR-053`): nothing to list, no sandbox to run in, every host
  refused, and a run holds no environment.
  """

  use Boundary, top_level?: true, check: [in: false, out: false]
  @behaviour Lagrange.Platform.Ports.Hosting

  @impl true
  def create_project(_tenant_id, _name, _opts), do: {:error, :no_hosting}

  @impl true
  def create_environment(_attrs, _opts), do: {:error, :no_hosting}

  @impl true
  def list_environments(_opts), do: {:ok, []}

  @impl true
  def list_installations(_project_id, _opts), do: {:ok, []}

  @impl true
  def decide_host(_host, _port), do: {:refuse, "this product grants no network access"}

  @impl true
  def grant_network(_attrs, _opts), do: {:error, :no_hosting}

  @impl true
  def record_host_request(_attrs, _opts), do: {:error, :no_hosting}

  @impl true
  def open_host_requests(_project_id, _opts), do: {:ok, []}

  @impl true
  def execute_in_sandbox(_record, _command, _opts), do: {:error, :no_sandbox}

  @impl true
  def destroy_sandbox(_ref), do: :ok

  @impl true
  def reserve_holder(_holder, _attrs, _opts), do: {:ok, nil}

  @impl true
  def attach_holder(_holder, _attrs, _opts), do: {:ok, nil}

  @impl true
  def record_holder_sandbox(_holder, _attrs, _opts), do: {:ok, nil}

  @impl true
  def record_holder_start(_holder, _attrs, _opts), do: {:ok, nil}

  @impl true
  def record_holder_restore(_holder, _restore, _opts), do: {:ok, nil}

  @impl true
  def detach_holder(_holder, _opts), do: {:ok, nil}

  @impl true
  def holder_attachment(_holder, _opts), do: {:ok, nil}

  @impl true
  def backfill_holders(_rows, _opts), do: {:ok, 0}

  @impl true
  def restore_holder(_holder, _opts), do: nil

  @impl true
  def live_sandboxes, do: []

  @impl true
  def registries, do: []

  @impl true
  def restart_preview(_environment_id), do: {:error, :no_sandbox}

  @impl true
  def migration_version(_path), do: {:error, :not_a_migration}
end
