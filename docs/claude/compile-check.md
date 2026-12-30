Always use `mix compile 2>&1 | grep -iE "error|exception"` (case-insensitive, no colon, no head limit) when checking compilation results.

**Why:** `mix compile` can report failures as `** (SomeException)` (no colon, mixed case) or plain `error:` lines, and errors can appear anywhere in the output — grepping only for `"error:"` with a colon or truncating with `head` misses these.

**How to apply:** Every time after editing a file and running mix compile, use the grep pattern above.

**Only with `MIX_ENV=test` (2026-12-30, agreed with the user):** the dev build belongs to the running dev server. After mix commands in the dev environment (`mix compile`, but also credo, sobelow, `gettext.extract`, `phx.routes`, which can compile too) the server still served two modules in their old version, probably because they were compiled past it. The test environment has its own build folder. Compile first and stop on an error, with its message: a check script that hid the compile output only showed "test failed".

The old views (`use PanWeb, :view`, e.g. `LayoutView`) don't have `~p`: use the route helpers there (`docs_path(@conn, :overview)`).
