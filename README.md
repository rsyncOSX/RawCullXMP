# RawCullXMP

A minimal, unsandboxed test app for [XMPSidecarKit](../XMPSidecarKit): RawCull's
rating workflow cut down to a thumbnail grid and a loupe, with the XMP
exchange from the design (export, import on reopen, copy with sidecars). It is
the package's end-to-end test before anything is built into RawCull.

**Local only.** Not sandboxed and not distributed. It writes `.xmp` sidecars
into the folder you open, so **use a copy of a shoot**.

## Run

```bash
swift run RawCullXMP
```

Or open `Package.swift` in Xcode and run the `RawCullXMP` scheme.

## Use

| Action | How |
| --- | --- |
| Open a folder of RAW files | **File › Open Catalog…** (⌘O) |
| Rate the selected photo | **X** reject · **P**/**0** keeper · **1**/**2** two stars · **3**/**T** · **4** · **5** · **⌫** clear |
| Move | ←/→ (or ↑/↓), or click a thumbnail |
| Export ratings to sidecars | **File › Export Ratings to XMP…** (⇧⌘E) |
| Import changed sidecars | Banner **Review Import…**, or **File › Import Ratings from XMP…** (⇧⌘I) |
| Copy rated RAW files with sidecars | **File › Copy Tagged Files…** (⇧⌘C), rsync with a dry run by default |

The full manual test plan, with a results table to fill in, is in [TESTING.md](TESTING.md).

A quick round trip to test with an editor:

1. Open a copy of a shoot, rate a few photos, export.
2. In Lightroom Classic run **Metadata › Read Metadata from Files** (Capture
   One: sidecar sync on; darktable: `appendExtension` naming is not used here).
   Check stars and rejects; change a few; save metadata to files.
3. Reopen the folder in RawCullXMP: the banner offers the import.
4. Copy tagged files to a test destination and check that each RAW file has
   its `.xmp` next to it.

## What comes from where

| Part | Source |
| --- | --- |
| Rating values, keys, filter | Copied from RawCull (`ImageReviewKeyboardPolicy`, `RatingDisplay`, `RatingFilter`) |
| Rating store | Simplified `CullingModel` / `SavedFiles`, including `applyRatingStates` |
| XMP adapter (keeper ↔ 1 star) | The code planned for RawCull's `XMPExchangeAdapter.swift` |
| Copy | `ExecuteCopyFiles`: NUL-separated list, `--from0 --files-from --itemize-changes --update` |
| Previews | RawParserKit (local package, RawCull's decoder) |
| XMP exchange and preview list | XMPSidecarKit and XMPSidecarUI (local package) |

Data: `~/Library/Application Support/RawCullXMP/` holds `ratings.json`,
`xmp-exchange.json` and temporary copy lists.

## What it does not test

- RawCull's security-scoped folder access (this app is not sandboxed).
- RawCull's real `CullingModel`, views and saved-decision format.

## Tests

```bash
swift test
```

The tests run the whole round trip on a temporary catalog (cull, export,
change ratings as an editor would, reopen, import) and copy with the real
`/usr/bin/rsync`.
