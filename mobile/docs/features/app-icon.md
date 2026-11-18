# App icon — 2026-10-30

## Behavior

Android and iOS show the new user-supplied navy book/coral bookmark logo on a cream background. The exact supplied image is retained at `assets/branding/reading_workspace_logo_second_third_palette.png`; `assets/branding/app-icon.png` is an identical square RGB 1024×1024 master. No crop or recoloring is applied. The previous master is retained as `previous-app-icon.png`, alongside the earlier `original-triptych.png`.

## Contracts and implementation

Only native icon resources and their local source artwork change. Android retains `@mipmap/ic_launcher`, legacy density PNGs and a new API 26+ adaptive resource. The adaptive foreground contains the complete artwork with padding; its opaque square extends beyond the normal mask viewport. The adaptive background uses cream `#F6EBE0`, sampled from the supplied image corner. iOS retains the existing AppIcon catalog filenames, sizes and Contents.json. No package/bundle/app-group identity, signing configuration, version, permissions, database path, UUID, annotation, original, backup, source locator or API contract changes. No runtime transport or dependency is added.

Regenerate from inside this project with `python3 tool/generate_app_icons.py` using Python with Pillow installed. The script requires no cloud checkout. The branding master and original are source assets; they are not added to the Flutter runtime asset bundle.

## Validation and limitations

Verification of the new logo on 2026-10-30: all 19 iOS catalog entries match declared dimensions and are RGB without alpha; all five Android legacy sizes pass inspection. The supplied original is retained byte-for-byte. The circular Android adaptive preview was visually inspected: the book and bookmark remain fully visible. `git diff --check` passes. Native builds and installation were not rerun for this asset update, so device and store acceptance remain unverified.

Check every iOS image against Contents.json, Android density sizes and XML references, RGB/no-alpha iOS exports, and preview circle/rounded-square adaptive masks. Build Android with `flutter build apk --debug --no-pub`; iOS requires a separately verified Xcode build. Signed upgrades, actual launcher caching/masks, adaptive animation, store and device acceptance require native testing. No themed monochrome variant is supplied.

Install updates over the existing app with the same identity and signing key; do not uninstall or clear storage to refresh an icon. A full native rebuild is required, not hot reload. This is temporary artwork using a common book motif; no exclusive-design or trademark-clearance claim is made.

## Quolivra product name — 2026-11-18

Android/iOS launcher and share-extension labels, Flutter app/about dialogs and native audio notifications/media titles use Quolivra. The suggested local ZIP filename is `quolivra.zip`. Documentation and store-listing drafts use the same name. Artwork and existing data contracts are retained; legacy identifiers and original asset filenames are compatibility references, not display names. See [naming decision](../decisions/057-quolivra-product-name.md).

Validation on 2026-11-18: Flutter analysis reported no issues; all 30 tests in `save_document_export_test.dart`, `local_backup_test.dart` and `reader_rendering_test.dart` passed, including legacy-backup preservation. The source scan found no remaining former product display labels. `git diff --check` passed. Native device and store acceptance remain unverified.
