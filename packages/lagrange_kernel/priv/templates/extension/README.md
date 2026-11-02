# my_app

A Lagrange extension. Install it into a product, which registers it in the
product declaration and writes its config keys:

```bash
mix igniter.install my_app
```

The entry it writes:

```elixir
extensions do
  extension MyApp.Extension
end
```

Spec namespace: `MY_APP_CAPABILITY` (`openspec/specs/MY_APP_CAPABILITY/spec.md`).
