# lagrange_hosting

Hosting generated applications, as an extension a product registers
(`platform/FR-034`): environments, deployments and BEAM sandboxes, the
publish pipeline, per-application data stores, secrets, settings and payment
connections, the AI gateway, and custom domains with the edge proxy and its
certificate gate.

A product that generates applications registers it with its product port:

```elixir
extensions do
  extension Lagrange.Hosting.Extension, options: [product: MyProduct.HostingPort]
end
```

`MyProduct.HostingPort` implements `Lagrange.Hosting.Product`. Without it the
boot stops naming the extension and the missing option. A product that does
not register the extension starts none of hosting's children, queues,
schedules or routes.

The package ships two migration templates under `priv/templates/migrations`
that rename stored `Axonn.Hosting.*` and `Axonn.Routing.*` job and outbox
names: `move_hosting_names.exs` with the pin that adopts the package, and
`move_the_old_node_hosting_names.exs` one release later.

Its host roles, in `priv/ansible/roles`, run when the product registers the
extension: `builder_storage`, `sandbox_prewarm`, `builder_platform`
and `gateway`, and the sandbox parts of the kernel's
`confinement` and `databases` (`deployment/FR-095`).

A product names its tenant provisioner role in the product's `names` section,
`provisioner_role "shop_provisioner"`, and runs `mix lagrange.host.playbook`. The
generated `group_vars/all/extensions.yml` carries it as `lagrange_provisioner_role`,
so the release environment renders it with no host variable (`deployment/FR-199`).
An inventory host variable of that name still outranks the table; remove it once
the name is declared.

It also ships the `mail` and `sms` items: an application sends mail through the
platform's SMTP gate (`SMTP_*`, `MAIL_FROM`, `MAIL_REPLY_TO`, cap
`MAIL_MONTHLY_MESSAGES`) and texts through `SMS_URL` with `SMS_TOKEN`. A product
names the application sender with the optional `mail_sender/1` callback.
