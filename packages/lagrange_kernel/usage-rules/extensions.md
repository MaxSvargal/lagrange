# Extensions

A package contributes to a product only through `Lagrange.Extension`
(`platform/FR-072`): its children, queues, crontab, routes, Ash domains,
migrations, capabilities, boot checks, config keys and suite fakes. Every
callback is optional. `mix lagrange.gen.extension APP` scaffolds a package.

```elixir
defmodule MyExt.Extension do
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def children(options), do: [{MyExt.Supervisor, options}]

  @impl Lagrange.Extension
  def queues, do: [my_ext: 2, {:capability, :app_hosting, {:my_ext_hosting, 1}}]

  @impl Lagrange.Extension
  def routes do
    quote do
      scope "/my-ext", MyExtWeb do
        pipe_through :browser
        get "/", PageController, :index
      end
    end
  end

  @impl Lagrange.Extension
  def config_keys, do: [{:my_ext, MyExt, [rates: [type: :string]]}]
end
```

`mix igniter.install APP` installs a package into a product
(`platform/FR-074`): it registers the extension, writes each `config_keys/0`
option with a default the product does not set into `config/runtime.exs`,
and adds `lagrange_routes()` to a router with `shell_pipelines` when the
extension has routes. A second run changes nothing. A package's
`<app>.install` task calls `Lagrange.Product.Installer.install/2`; the
scaffold writes one. A product without a section gets the default set
written out with the new extension, so nothing else changes.

The product registers it, in start order:

```elixir
extensions do
  extension(MyExt.Extension, options: [port: MyApp.Ports.MyExt])
end
```

- Without an `extensions` section a product runs the default set (model
  access and storage; billing runs in the kernel). An empty section runs the
  kernel only. The kernel (platform services, engine, observability) always
  runs and is never registered.
- A registered module must implement `Lagrange.Extension`, once; otherwise
  the product does not compile.
- Wrap a child, queue or cron entry as `{:capability, name, entry}` to start
  it only when the product holds `name`: declared under `capabilities`, or in
  a registered extension's `provides/0`.
- The boot stops when two extensions give one queue different limits or
  provide one capability, when a `requires/0` capability is not held, when a
  `config_keys/0` key has the wrong type, or when a declared inbound source
  has no `/webhooks/:source` route. A domain missing from `ash_domains` app
  env, or `available` jobs on a queue nothing runs, only warns.
- `options:` reach `children/1`; wire a port through them, never by naming
  another extension.
- A product starts all of it through one child, `{Lagrange.Platform, product:
  MyApp.Product}`. An extension's children, queues and crontab reach the tree from
  here; a product lists none of them.
- `suite/0` names what a product's suite takes: `config:` rows of fakes, `reaper:`,
  `sweeper:` and `storage:`. `LagrangeTestKit.start_platform/1` reads them; a product
  repeats none in `config/test.exs`.
- A `config_keys/0` key with `default:` holds what a product leaves out, so a product
  sets only a value of its own. `former:` names the variable's earlier names.
- The router mounts every route with one call, after the pipelines:

  ```elixir
  use AshAuthentication.Phoenix.Router
  import LagrangeWeb.Router
  shell_pipelines()
  lagrange_routes()
  ```

  `lagrange_routes/1` takes `layouts:` (a module with `root/1` and `auth/1`,
  which also gives `/sign-in`, `/register` and `/reset` pages of their own),
  `auth_overrides:` (in place of the kit's) and `except:` (`:auth`). A group left out answers not found, so remove the links
  to it too. The organization picker (`/organizations`), the invitation page
  (`/invitations/:id`) and the export link (`/exports/:token`) are the
  product's, built on `LagrangeWeb.SessionBinding`,
  `Lagrange.Accounts.Invitation.state/1` and
  `Lagrange.Tenancy.download_export/2`.

- With no `migration_apps`, the repo migrates the kernel's layers, the
  `migrations_path/0` of each extension the product runs, then its own.

## Ask before the deploy

`mix lagrange.doctor` runs the same checks without starting the tree and
prints one `ok|warn|fail|skip CHECK DETAIL` line each; a failing line names
the key or command that fixes it, never a value (`platform/FR-073`).

- `--json` prints the same results as a list of `check`, `status`, `fix`.
- `--env prod` runs them under prod config; export the host's variables
  first, or `config/runtime.exs` fails on the first missing one.
- `--skip CHECK` leaves one out, printed as `skip`.
- A release runs `bin/<release> eval 'Lagrange.Platform.Application.doctor!()'`;
  the slot's setup unit runs it before migrations, so a failing check stops
  the deploy before the switch.
- Add a check as an extension's `boot_checks/0`; never a second list.

## Setup steps and operator commands

- `Lagrange.Platform.Release.setup/0` runs the kernel's steps, then each
  registered extension's `setup_steps/0` (`[{name, fun}]`, the shape of
  `steps/0`), the product's own last (`platform/FR-224`). A host's setup unit
  runs it unless the product sets `lagrange_release_module`. Declare a seed
  there; never write a product `Release.setup/0`.
- Declare an operator command as `{name, {module, function}, summary}` in
  `operator_commands/0`; the function takes string arguments and returns
  `{:ok, line}` or `{:error, line}`. `mix lagrange.op NAME ARGS` runs it in
  development and `Lagrange.Platform.Release.op/2` in a release
  (`platform/FR-225`). The kernel declares `operators.*` and
  `telegram.register` (`Lagrange.Accounts.Notification.Telegram.register/0`).
