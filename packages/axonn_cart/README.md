# AxonnCart

Products in the application's own database and a cart that keeps them
across visits: an add-to-cart form for any page, a `/cart` page with each
line, its price and the total, and the cart's count. The cart lives in the
visitor's signed session cookie, so it needs no account. It gives the
application a database when it has none.

```bash
mix igniter.install axonn_cart
```

The installer writes the resource, the cart, its page and their tests once.
After that, they belong to the application.
