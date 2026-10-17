The person watching this run has said the following since it started. These
are instructions from them, not context: follow them, and say what you did
about each one.

{% for directive in directives %}{% unless forloop.first %}

- {% else %}- {% endunless %}to the {{ directive.role }}: {{ directive.body }}{% endfor %}

