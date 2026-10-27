This run continues a conversation. The same person already asked for the
following in earlier builds of it, oldest first. Treat what they said and
confirmed there as said: do not ask it again, and keep it unless their
newest message changes it.

{% for turn in turns %}{{ forloop.index }}. The person asked: {{ turn.instruction }}. That build {{ turn.ended }}.{% if turn.brief != "" %}{% if turn.confirmed %} The person confirmed the brief as {{ turn.brief }}.{% else %} Its brief settled as {{ turn.brief }}.{% endif %}{% endif %}
{% endfor %}
