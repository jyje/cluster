# Homer dashboard

The start page at `https://app.jyje.online` is a Homer dashboard. It is made by the homer-operator from one `Dashboard` resource, and its cards come from two places: Ingresses and HTTPRoutes that are discovered automatically, and cards written by hand in that resource.

## Where it lives

| Part | Location |
| :-- | :-- |
| Operator | Application `homer-operator` |
| Dashboard resource and cards | `clusters/r4spi/apps/homer-instance.yaml`, the `Dashboard` named `homer`, under `homerConfig.services` |
| Namespace | `homer-instance` |

## Add or change a card

Edit `homerConfig.services` in `homer-instance.yaml`. A card is an item in one of the groups:

```yaml
- parameters:
    name: "Airflow"
    logo: "https://example.com/logo.svg"
    subtitle: "Workflow scheduler"
    tag: "airflow #workflow #dag"
    url: "https://airflow.app.jyje.online"
    type: "Ping"
```

- `type: "Ping"` shows a status dot. Without `endpoint` the dashboard requests `url`. Set `endpoint` (and `method: "GET"` if the check needs it) when the root page is not a good health signal, for example when it answers 404 or needs a login. The check runs in the browser, so the endpoint must allow the dashboard origin.
- Tags follow one pattern: the app name first, then two to four words that describe it, for example `litellm #llm #proxy #gateway #openai`.
- Items sort by name inside a group. `order: "-1"` moves a card to the bottom, and it needs homer-operator 1.2.4.
- Group names carry a number (`1. Applications`, `2. Dashboards`, `3. Management`, `4. External Links`). The operator sorts groups by name, so the number is the only way to set their order. To add a card to a group, use its exact name.

The Application values live in the Application, so after merging a change, sync `apps` first and then `homer-instance`.

## Automatic discovery

The operator builds cards from Ingresses and HTTPRoutes. `ingressSelector` and `httpRouteSelector` are unset, which means "match everything", so a new app needs no change in `homer-instance.yaml`.

| Rule | Effect |
| :-- | :-- |
| `domainFilters: [app.jyje.online]` | Only hosts under that domain become cards. Development and staging hosts stay out. |
| No `serviceSelector` | Services are not discovered. |
| `item.homer.rajsingh.info/hide: "true"` | The Ingress gets no card. |

Give a new Ingress these annotations, otherwise the card is named after the object and lands in a group named after the namespace:

```yaml
item.homer.rajsingh.info/name: "Airflow"
item.homer.rajsingh.info/subtitle: "Workflow scheduler"
item.homer.rajsingh.info/logo: "https://example.com/logo.svg"
item.homer.rajsingh.info/tag: "airflow #workflow #dag"
item.homer.rajsingh.info/type: "Ping"
service.homer.rajsingh.info/name: "1. Applications"
service.homer.rajsingh.info/icon: "fas fa-rocket"
```

A discovered card merges into a hand-written card when both the group name and the card name are the same. The hand-written fields win, except `url` and `subtitle`, which come from the Ingress. A different name or group makes a second card.

Hidden today: `error-pages` (not an app) and `gameplane` (its card is hand-written and has no matching annotations).

Two cases can show an extra card for a while:

- Two Ingresses with the same host in different namespaces, for example during a move between namespaces. Remove the old one.
- A temporary certificate challenge Ingress under the filtered domain, while a certificate is issued.

## Checks after a change

- Argo CD shows `homer-instance` as Synced and Healthy.
- The rendered configuration has the cards you expect:

  ```bash
  kubectl -n homer-instance get cm homer-homer -o jsonpath='{.data.config\.yml}'
  ```

- Open the dashboard and check the new card, its link and its status dot.
