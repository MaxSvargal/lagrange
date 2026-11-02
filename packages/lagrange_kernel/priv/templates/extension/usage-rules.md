# my_app usage rules

- Install the package with `mix igniter.install my_app`: it registers
  `extensions do extension MyApp.Extension end` in the product
  declaration and writes each config key with a default the product does not
  set. It contributes its
  children, queues, crontab and Ash domains only through
  `MyApp.Extension`.
- Read app env only in the package's config module; map OS env to config in
  the product's `runtime.exs`.
- Gate a child, queue or cron entry on a capability as
  `{:capability, name, entry}`.
