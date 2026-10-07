# AxonnOwnerArea

A page at `/owner` that only the application's owner opens, behind the
password in `ADMIN_PASSWORD`. Other catalog items list their owner pages
there. While `ADMIN_PASSWORD` is unset, the area stays locked.

```bash
mix igniter.install axonn_owner_area
```

The installer writes the router pipeline, the page, its configuration and
its test once. After that, they belong to the application.
