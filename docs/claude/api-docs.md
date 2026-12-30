The API documentation is generated from the code (project #768, finished 2026-12-30). There is no hand-written copy: `pages/api.md` in the qed site only points to it.

- Pages: `/docs/api` (explanations, list of all endpoints), `/docs/api/<tag>`, `/docs/api/objects`. `PanWeb.Live.Docs.Api` has the texts and markup, `PanWeb.Api.Docs` turns the spec into page data. English only, no gettext. No external viewer, the user's decision (#794).
- Spec: `/jsonapi/openapi.json`, `PanWeb.Api.ApiSpec` with `open_api_spex`. Paths come from the router, descriptions from the `operation` next to the controller action, objects from `PanWeb.Api.Schemas`.
- **A new API route needs an `operation`**, otherwise `api_spec_test.exs` fails. Exceptions are in its `@undescribed`: the spec itself, `get_token` and the PUT twins of PATCH routes.
- **A new attribute in a JSON view needs the schema too**: schemas are strict, and tests check responses with `PanWeb.ApiSpecHelpers` (`get_with_spec/2`, `post_with_spec/3`, …).
- A new tag gets its page by itself; its panel color is set in `@purposes`.
- Not part of it: request validation with `CastAndValidate`. It would change the API's behaviour and needs its own decision.
- Existing clients come first: `GET` of a single like, follow, subscription, OPML file or backlog feed answers with a list of one entry, and stays that way (#819).
