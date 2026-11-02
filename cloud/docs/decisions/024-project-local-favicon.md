# 024 — Project-local favicon source

Date: 2026-10-30

Keep an independent copy of the chosen branding master in `web/branding/` and generate static ICO/PNG resources with an optional Pillow maintenance script. Builds use committed public files without Pillow, mobile source paths, runtime icon packages or external icon services. Keep favicon integration limited to document metadata, preserving cloud authorization and API contracts. See [behavior and validation](../features/app-icon.md).

Branding update, 2026-10-30: use the newly supplied cream/navy/coral master for favicon resources and a generated local 256px logo on the sidebar and sign-in page. Retain the previous master and exact new original. Public logo assets do not grant content access.
