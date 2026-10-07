# AxonnContact

A contact page whose form stores each message a visitor sends, and an owner
page at `/owner/messages` that lists them, newest first. It needs
`axonn_owner_area`, and gives the application a database when it has none.

```bash
mix igniter.install axonn_contact
```

The installer writes the resource, the form, the pages and their tests once.
After that, they belong to the application.
