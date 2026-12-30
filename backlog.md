# Backlog

Open work items and pending design decisions, kept here (rather than only in
Claude's per-machine memory) so they survive across computers. Last synced
2026-11-05.

---

## Open backlog items

### Miscellaneous open items

- **#768 API docs as OpenAPI 3, generated from code** (2026-12-19): the API
  documentation (`pages/api.md` in the qed site
  `/daten/DATA/rust/sites/blog.panoptikum.social`) is written by hand and
  drifts from the code; replace it with an OpenAPI 3 spec. Decided
  (#777–#781): `open_api_spex` next to the controller actions, API
  responses checked against the schema in tests, request validation with
  `CastAndValidate` not part of this (it changes the API's behaviour and
  needs its own decision). The pilot is built (2026-12-30): `POST /users` and
  the 6 public podcast GET routes, served at `/jsonapi/openapi.json`; code in
  `lib/pan_web/api/api_spec.ex` and `schemas.ex`. Still open:
  - The other 62 routes; actions without a description are marked
    `operation :name, false` in the two pilot controllers.
  - Choose the viewer (Swagger UI, Redoc or Scalar): self-hosted, no CDN
    (CSP, no third-party loads); api.md then links to it.

- **#786 Update the dependencies** (2026-12-30): due anyway, and `mix
  hex.audit` / `npm audit` report advisories: plug 1.20.4 (2 high: EEF-CVE-2026-135639 multipart
  header lines, EEF-CVE-2026-130409 nested parameter keys; 1 low:
  EEF-CVE-2026-155471), mint 1.12.1 (medium: EEF-CVE-2026-155482),
  postcss-selector-parser via @tailwindcss/typography (moderate, npm only
  offers a breaking downgrade to 0.5.4). Newer: plug 1.21.0, mint 1.12.2.

- **#787 `GET /jsonapi/categories` has no route** (2026-12-30): the
  `index` action (tree of categories) exists in the API's
  `CategoryController`, but the router only has `:show`. Removed from
  api.md; add the route or delete the action.

- **#788 Check findings that predate the #768 pilot** (2026-12-30):
  - `mix gettext.extract --check-up-to-date` fails: line references to
    `lib/pan_web/live/search.ex` in `frontend.pot` are outdated.
  - `mix sobelow` reports `File.write!` and `File.rm` in
    `lib/pan/feed_probe.ex:193` and `:195` (low confidence): review, then fix
    or mark as known.
  - `mix credo` reports `Pan.Parser.Download.follow_head` (nested too deep)
    and `PanWeb.Podcast.probe_url` (too complex).

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.
