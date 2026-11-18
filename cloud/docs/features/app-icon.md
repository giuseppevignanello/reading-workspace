# Web logo and favicon — 2026-10-30

## Behavior

Browser tabs, the sidebar and the sign-in page use the new user-supplied navy book/coral bookmark logo on a cream background, matching the mobile launcher icon. A 180px Apple touch icon is also provided for compatible saved website shortcuts. This does not add PWA installation or offline functionality.

## Contracts and implementation

`web/index.html` references `/favicon.ico` (16/32/48px), `/favicon.png` (64px) and `/apple-touch-icon.png` (180px). `web/branding/app-icon.png` is the project's own RGB 1024px master, copied from `reading_workspace_logo_second_third_palette.png` without cropping or recoloring. The exact supplied file and `previous-app-icon.png` are retained in the same directory. `web/public/logo.png` (256px) supplies the decorative image beside the existing product name on the sidebar and sign-in page. Run `python3 tools/generate_favicons.py` from `web/` with Pillow installed to regenerate. No mobile paths are read during generation or builds. The previous starter SVG is retained as an unreferenced asset.

No API, session, CSRF, ownership, subscription, storage, UUID or source-locator contracts change. These public branding resources convey no cloud-content entitlement; existing account and active-subscription gates remain required. No runtime dependency or network service is introduced.

## Validation and limitations

Verification of the new logo on 2026-10-30: `npm run build`, `npm run lint` and all 53 web tests pass. The build retains the existing large-chunk advisory. PNG sizes (64/180/256px), ICO frames (16/32/48px), exact preservation of the supplied original and byte-for-byte matches between all four public/built branding assets pass inspection. `git diff --check` passes. Runtime domain/authorization behavior is unchanged.

Validate PNG/ICO dimensions and index references and run `npm run build` from `web/`. Confirm the built favicon files match source assets. Browser/OS caches may delay a visible update; try a fresh tab or browser cache refresh. Native store acceptance and an exhaustive similarity/trademark search are outside this asset integration. The book motif is common and no exclusivity is asserted.

## Quolivra product name — 2026-11-18

The web title, sidebar and sign-in/subscription screens, FastAPI service title and extraction User-Agent use Quolivra. The Python distribution is `quolivra-cloud`; the import package remains `workspace`. Cloud JSON downloads suggest `quolivra.json`. Documentation and store-listing drafts use the same name. Artwork and existing data contracts are retained; legacy identifiers and original asset filenames are compatibility references, not display names. See [naming decision](../decisions/026-quolivra-product-name.md).

Validation on 2026-11-18: all 58 web tests and all 46 backend domain/authorization tests passed; web production build and lint passed. The build reports the existing large-chunk advisory. The source scan found no remaining former product display labels. `git diff --check` passed. Native device and store acceptance remain unverified.
