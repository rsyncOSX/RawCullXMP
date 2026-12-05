# RawCullXMP test plan

A complete manual test of XMPSidecarKit through RawCullXMP: rating, export,
import, conflicts, edge cases and copy. Work through the sections in order;
later sections build on the state earlier ones leave behind. Fill in the
**Result** column (✅ pass · ❌ fail · ⚠️ odd) and add notes, then report the
filled-in file.

Tested on: `2026-12-04`, `2026-12-05` · macOS: `27.2.1` · XMPSidecarKit commit: `75f4470` ·
Editors used: `DxO PhotoLab 9`

Test folder used: `~/XMPTest` (flat, no `A` subfolder): 10 ARW from `Moskus`,
DxO sidecars for `DSC06785`, `DSC06795`, `DSC06798` (all `Rating 0`). No
RAW+JPEG pair and no DNG yet, so 2.3's DNG/JPEG rows can't be tested.

## 0. Setup

**Always work on a copy.** RawCullXMP writes `.xmp` files into the folder.

```bash
export TEST=~/Pictures/XMPTest
mkdir -p "$TEST/A" "$TEST/Copy"
```

Folder **A** needs about 10 proprietary RAW files (ARW, NEF, CR3, …). For the
editor and edge-case sections it should also contain:

| File | Why |
| --- | --- |
| At least one RAW with an **existing DxO PhotoLab sidecar** (e.g. `DSC06780.ARW` + `DSC06780.xmp` from `Moskus`) | Patch a sidecar written by another app |
| One **RAW+JPEG pair** (`X.ARW` + `X.JPG`) | Shared sidecar name |
| One **DNG** | Embedded-XMP format, no sidecar |

```bash
cp /Users/thomas/Pictures_raw/2023/Moskus/DSC0678*.{ARW,xmp} "$TEST/A/"   # adjust to taste
ls "$TEST/A"
```

Start with a clean app state (removes this test app's ratings and exchange
records, nothing else):

```bash
rm -f ~/Library/Application\ Support/RawCullXMP/{ratings.json,xmp-exchange.json}
```

Run the automated tests first, then the app:

```bash
cd /Users/thomas/GitHub/RawCull/XMPSidecarKit && swift test
```

```bash
cd /Users/thomas/GitHub/RawCull/RawCullXMP && swift test && swift run RawCullXMP
```

Useful while testing:

```bash
cat "$TEST/A/DSC06780.xmp"
```

```bash
cp "$TEST/A/DSC06780.xmp" "$TEST/DSC06780.before.xmp"   # snapshot before a write
```

```bash
diff "$TEST/DSC06780.before.xmp" "$TEST/A/DSC06780.xmp"   # what a write changed
```

### Reference: rating mapping

| RawCull key | Stored in app | Written to `xmp:Rating` | Preview shows |
| --- | --- | --- | --- |
| *(none)* / ⌫ | unrated | not written; `0` if cleared after an exchange | – |
| X | reject (-1) | `-1` | reject |
| P or 0 | keeper (0) | `1` | 1★ |
| 1 or 2 | 2 | `2` | 2★ |
| 3 or T | 3 | `3` | 3★ |
| 4 / 5 | 4 / 5 | `4` / `5` | 4★ / 5★ |

Import maps back the same way: `1` → keeper, `0` or missing → unrated.

---

## 1. Open, rate and filter

| # | Step | Expected | Result | Notes |
| --- | --- | --- | --- | --- |
| 1.1 | ⌘O, open folder **A** | Grid lists RAW, JPEG and DNG files, sorted by name; `.xmp` files are not listed. Status bar: `N photos · 0 rated · K sidecars` (K = existing DxO sidecars) | ✅ | 10 ARW sorted by name, no `.xmp` listed; `3 sidecars` = the 3 DxO files. Note: "rated" counts rejects and keepers too |
| 1.2 | Banner on open | Only if an existing sidecar has a rating ≠ 0: "…photos have ratings in XMP sidecars." For the DxO file with `Rating 0`: **no banner** | ✅ | DxO sidecars all `Rating 0`, no banner |
| 1.3 | Rate with X, P, 2, 3, 4, 5 on six RAW files | Thumbnail labels: Rejected, Keeper, ★★ … ★★★★★ | ✅ | Rejected, Keeper, ★★–★★★★★ shown; `ratings.json` has -1, 0, 2, 3, 4, 5 |
| 1.4 | Press 1 on another file | Gets ★★ (1 is never stored) | ✅ | `DSC07119` shows ★★; `ratings.json` stores 2 |
| 1.5 | ⌫ on a rated file | Rating cleared | ✅ | `DSC06826` and `DSC06859` cleared: gone from `ratings.json`, status bar 8 → 6 rated |
| 1.6 | ←/→ and ↑/↓ | Selection moves; loupe follows | ✅ | |
| 1.7 | Filter: Rejected, Keepers, ★★ … ★★★★★, All | Grid shows only matching files | ✅ | Each filter showed exactly the matching files; ★★★★ empty |
| 1.8 | Quit and relaunch, reopen **A** | Ratings are still there | ✅ | `ratings.json` keeps all 8 ratings for `/Users/thomas/XMPTest/` |

## 2. First export

Leave at least two RAW files unrated. Rate the DxO-sidecar file (e.g. 3).

| # | Step | Expected | Result | Notes |
| --- | --- | --- | --- | --- |
| 2.1 | Snapshot the DxO sidecar (`cp … before.xmp`) | | ✅ | 2026-12-05: snapshot of `DSC06795.xmp` (DxO, kit-edited, 5★) |
| 2.2 | ⇧⌘E | Preview lists **Create sidecar** for rated RAW files without a sidecar, **Update sidecar** for the DxO file. Button reads "Export N Files" | ✅ | `DSC06795` 5★→4★ *Update sidecar*, `DSC07119` *Create sidecar*; "Export 2 Files". Unchanged rows hidden behind "Show unchanged (7)" |
| 2.3 | Check the skipped rows (always shown) | Unrated RAW: *Skipped: no rating in app*. DNG: *Skipped: editor reads the XMP inside this file*. JPEG of the pair: *Skipped: sidecar belongs to X.ARW* | ✅ | `DSC07124` *Skipped: no rating in app*, shown with unchanged hidden. No DNG or RAW+JPEG pair in the folder, so those rows are untested |
| 2.4 | Keeper row | App column shows **1★** | ✅ | Show unchanged: the five keepers show 1★ in the App column |
| 2.5 | Summary line | Counts match the rows (e.g. `5 create · 1 update · 3 skipped`) | ✅ | `1 create · 1 update · 1 skipped · 7 unchanged` |
| 2.6 | Export | Result list: "Sidecar written" per file; no errors | ✅ | 8 sidecars written, no errors. 2026-12-05: 2 written, status bar 8 → 9 sidecars |
| 2.7 | `ls "$TEST/A"` | One `.xmp` per rated RAW, named `NAME.xmp`. **No** `.xmp` for unrated RAW, DNG or the JPEG. No leftover `.*.tmp` files (`ls -a`) | ✅ | One `.xmp` per rated RAW; none for unrated 07119/07124; no `.tmp` left |
| 2.8 | `cat` a new sidecar | Minimal file: `xmp:Rating` and `xmp:MetadataDate` (current time, your time zone offset) | ✅ | `xmp:Rating` + `xmp:MetadataDate` `2026-12-04T15:47:35+01:00`; keeper `1`, reject `-1` |
| 2.9 | `diff` the DxO sidecar against the snapshot | **Only** the `<xmp:Rating>` value changed and an `<xmp:MetadataDate>` line was added after it. Keywords, `DateTimeOriginal`, packet wrapper, indentation untouched | ✅ | All 3 DxO files: only `<xmp:Rating>` 0→3/4/5 and a `<xmp:MetadataDate>` line after it. 2026-12-05, second edit of `DSC06795`: only the rating 5→4 and the existing `MetadataDate` replaced, no second date added |
| 2.10 | Status bar | `… rated · K sidecars` count went up | ✅ | 3 → 8 sidecars. Status bar had an uneven gap after the path, fixed in `cd2ae0a` |
| 2.11 | Export again (⇧⌘E) | Everything *Unchanged* or *Skipped*; button "Export 0 Files", disabled | ✅ | 2026-12-05, all in sync: rows *Unchanged* or *Skipped*, "Export 0 Files" disabled |
| 2.12 | Reopen **A** | No banner (your own export is not offered back as an import) | ✅ | |

## 3. Round trip with an editor

Do this with each editor you use. Close RawCullXMP or at least don't act in
it while the editor writes.

- **Lightroom Classic:** *Metadata › Read Metadata from Files*; after changes
  *Metadata › Save Metadata to Files* (⌘S).
- **Capture One:** sidecar XMP sync set to *Full sync* (or *Load* then *Sync*).
- **DxO PhotoLab:** XMP sidecar sync turned on in Preferences; read/write
  metadata from the image browser if not automatic.

| # | Step | Expected | Result | Notes |
| --- | --- | --- | --- | --- |
| 3.1 | Open **A** in the editor and read metadata | Stars match RawCullXMP. Keeper shows as 1 star | ✅ | DxO PhotoLab 9, 2026-12-05: all stars match; keeper `DSC07118` shows ★1 |
| 3.2 | How does the editor show a **reject** (`-1`)? | Record what you see (Bridge shows Reject; others may ignore it or show 0 stars) | ⚠️ | DxO PhotoLab 9 shows the reject `DSC06876` (`-1`) as 0 stars with no reject mark in the thumbnail |
| 3.3 | In the editor: change 3 ratings, set one to 0 stars, rate one previously unrated RAW; save metadata to files | | ✅ | DxO PhotoLab 9: 06826, 06859, 07124 (unrated) and 06876 (reject) → 3★; 06780, 06785, 06795, 06798 → 1★; 07119 → 0. Clicking a star sets that rating; clearing needs the 0 key. DxO also rewrote the kit's minimal sidecars in its full format when it showed them, ratings unchanged |
| 3.4 | `diff` the DxO sidecar again | Editor's own changes; note whether it kept or rewrote `xmp:MetadataDate` | ✅ | DxO moves `xmp:Rating` after `MetadataDate`, adds `xmpMM:PreservedFileName`, and keeps the old `xmp:MetadataDate` (never updates it). It rounded `DateTimeOriginal` `.537` → `.536` on `DSC06785`. Change detection uses the file digest, so the stale date does not matter |
| 3.5 | Reopen **A** in RawCullXMP | Banner: "N photos have new ratings in their XMP sidecars. N can be imported." | ✅ | After ⌘O: "9 photos have new ratings in their XMP sidecars. 9 can be imported."; status bar 10 sidecars. The app only rescans on open, so the folder must be reopened after the editor writes |
| 3.6 | **Review Import…** | **Import 4★** etc. for changed files; **Import unrated** for the one set to 0; the newly rated file is listed too | ✅ | 4× *Import 1★* (keeper), `DSC07119` *Import unrated*, 4× *Import 3★* (incl. the reject `DSC06876`); `9 import · 1 unchanged`; `DSC07118` (DxO rewrote it, same rating) *Unchanged* |
| 3.7 | Import | Result list "Imported: …"; grid updates; banner gone | ✅ | "Imported: Keeper / ★★★ / unrated" per file; grid updated; banner gone; status bar 7 → 9 rated |
| 3.8 | Editor set 1 star on a file | Imported as **Keeper** | ✅ | DxO 1★ on 06780, 06785, 06795, 06798 imported as **Keeper** |
| 3.9 | ⇧⌘I again | Nothing left to import | ✅ | "10 unchanged", "Import 0 Ratings" disabled |
| 3.10 | ⇧⌘E | Nothing to export (all *Unchanged*) | ✅ | "10 unchanged", "Export 0 Files" disabled |
| 3.11 | Change a keyword/caption **only** in the editor, save, reopen in RawCullXMP | No banner; import shows *Unchanged* (rating didn't change) | | |

## 4. Change detection and conflicts

| # | Step | Expected | Result | Notes |
| --- | --- | --- | --- | --- |
| 4.1 | Change a rating in RawCullXMP, then ⇧⌘I | That file: *Skipped: app changed, export first* | ✅ | `DSC06826` app 3→4: *Skipped: app changed, export first* |
| 4.2 | Change a rating in the editor only (save), then ⇧⌘E in RawCullXMP | That file: *Skipped: sidecar changed, import first* | ✅ | `DSC06795` sidecar 1→2 (text edit): *Skipped: sidecar changed, import first* |
| 4.3 | Same file: change in RawCullXMP **and** to a different value in the editor | Banner counts it as a conflict ("…conflict with changes made here"). Preview: **Conflict** with a picker | ✅ | `DSC06876` app 2, sidecar 4: picker in both previews; after an import the banner read "1 photos have new ratings in their XMP sidecars. 1 conflict with changes made here." |
| 4.4 | Same file changed on both sides to the **same** value | *Unchanged*, no conflict | ✅ | `DSC07124` app and sidecar both 3→5: *Unchanged* |
| 4.5 | Conflict in **export**, leave picker on *Skip* | Not counted in the button; file untouched after export | ✅ | "Export 1 Files" (conflict not counted); `DSC06876` byte-identical after export |
| 4.6 | Conflict in export, **Keep app** | Sidecar gets the app rating | ✅ | `DSC06876` sidecar 4→2 with a new `MetadataDate`; app kept 2 |
| 4.7 | Conflict in export, **Keep sidecar** | App takes the sidecar rating; sidecar untouched | ✅ | `DSC06826` app 5, sidecar 2: result "Imported: ★★", app 2, sidecar byte-identical |
| 4.8 | Conflict in **import**, **Keep sidecar** | App takes the sidecar rating | ✅ | `DSC06859` app 4, sidecar 3: app took 3 |
| 4.9 | Conflict in **import**: open the picker | Only *Keep sidecar* and *Skip* (import never writes, so *Keep app* is offered on export only). With *Skip*, the conflict shows again on the next import and export, until export with **Keep app** resolves it | ✅ | Import picker offers only *Keep sidecar* and *Skip*; export offers *Keep app*, *Keep sidecar*, *Skip*. A skipped conflict showed again in the banner and in export |
| 4.10 | Clear (⌫) a rating that was exported, then ⇧⌘E | **Clear rating in sidecar**; after export the sidecar has `xmp:Rating` `0` and a new `xmp:MetadataDate`, nothing else changed. ⇧⌘I then shows *Unchanged*. A file never rated in the app is still *Skipped: no rating in app* | ✅ | `DSC06826`, `DSC06859` cleared after the 15:47 export; at 20:14 both got `xmp:Rating="0"` and a new `xmp:MetadataDate`, nothing else changed; records hold no rating. Import planned afterwards: both *Unchanged*; unrated `DSC07119`, `DSC07124` *Skipped: no rating in sidecar* |
| 4.11 | Delete one sidecar in Finder, then ⇧⌘I | *Skipped: no rating in sidecar*; app rating **kept** | ✅ | `DSC06780.xmp` moved away: *Skipped: no rating in sidecar*, app keeper kept |
| 4.12 | …then ⇧⌘E | **Create sidecar** for that file | ✅ | *Create sidecar*; new minimal sidecar with `xmp:Rating="1"` |

## 5. Safety and unusual sidecars

Edit sidecars with a text editor (TextEdit in plain-text mode, or `nano`).
Reopen the folder or reopen the preview after each edit.

| # | Step | Expected | Result | Notes |
| --- | --- | --- | --- | --- |
| 5.1 | **Stale file:** open the export preview with a file to update, then edit that sidecar's rating in a text editor, then click Export | That file fails with "The sidecar changed after the preview was made."; others written; the edited sidecar keeps your edit | ✅ | `DSC07124`: "The sidecar changed after the preview was made."; the outside edit (3) kept, app rating unchanged |
| 5.2 | Same for import: open import preview, edit the sidecar, Import | That file fails as stale; app rating unchanged | | |
| 5.3 | Set a rating to `2.5` | *Skipped: rating "2.5" is not a whole number from -1 to 5*, shown as a problem. File never written by export | ✅ | Red *Skipped: rating "2.5" is not a…* in both previews; file byte-identical after export |
| 5.4 | Set a rating to `7` | Same as 5.3 | ✅ | Same for `7` |
| 5.5 | Put `xmp:Rating` in the file **twice** (attribute and element) | *Skipped: rating stored in a form RawCull does not change* (or a "not valid XMP" failure, if the parser rejects the duplicate); either way the file is untouched | | |
| 5.6 | Truncate a sidecar (delete the last half) | Row shows a failure "The sidecar is not valid XMP: …"; other files unaffected; file untouched | ❌ | **Not rejected.** A sidecar cut after the `rdf:Description` opening (700 bytes) parses through ImageIO as a sidecar with no rating: export shows *Skipped: sidecar changed, import first*, and import offers **Import unrated**, which would clear the app rating. See Failures. **Fixed** in XMPSidecarKit (strict XML check before ImageIO); retest |
| 5.7 | Add `xmlns:MicrosoftPhoto="http://ns.microsoft.com/photo/1.0/"` and `MicrosoftPhoto:Rating="50"` to a sidecar, change the app rating, ⇧⌘E | Row note: "Also has a Windows rating (50) that will not be changed"; after export only `xmp:Rating` changed | ✅ | Orange note "Also has a Windows rating (50) that wi…"; after export only `xmp:Rating` and `xmp:MetadataDate` changed, `MicrosoftPhoto:Rating` 50 kept |
| 5.8 | Rename a sidecar to upper case `NAME.XMP` | Found and updated in place; no second `NAME.xmp` created | ✅ | `DSC06859.XMP` updated in place, no lowercase file created |
| 5.9 | A sidecar with the rating as an attribute (`xmp:Rating="3"`) vs element (`<xmp:Rating>3</xmp:Rating>`) | Both updated in their own form (check with `diff`) | | |
| 5.10 | Change two ratings, make the folder read-only (`chmod 555 "$TEST/A"`), ⇧⌘E | Each file fails with "The sidecar could not be written: …"; no sidecar changed, app does not crash. Restore with `chmod 755 "$TEST/A"` and export again | ✅ | "The sidecar could not be written: You don't have permission to save the file “.DSC06876.xmp.<uuid>.tmp” in the folder “XMPTest”."; no file changed, no crash |
| 5.11 | During any export: `ls -a "$TEST/A"` afterwards | No `.NAME.xmp.<uuid>.tmp` files left behind | ✅ | No `.tmp` files after any export, including the failed one in 5.10 |
| 5.12 | Replace one sidecar with a symbolic link (`mv NAME.xmp /tmp/ && ln -s /tmp/NAME.xmp NAME.xmp`), change its app rating, ⇧⌘E | Row fails with "The sidecar could not be read: NAME.xmp is not a regular file"; the link and its target are untouched. Copy (6.x) does not list it. Restore the file afterwards | ✅ | Export: "The sidecar could not be read: DSC07124.xmp is not a regular file"; link and target untouched. Import follows the link (by design) |
| 5.13 | Convert a sidecar without a rating to CRLF line endings (`perl -pi -e 's/\n/\r\n/' NAME.xmp`), rate it in the app, ⇧⌘E | Written; `cat -v NAME.xmp` shows `^M` at the end of every line, including the added `xmp:Rating` and `xmp:MetadataDate` | | |
| 5.14 | A sidecar whose first `rdf:Description` declares only `xmlns:xmpMM` and a second declares `xmlns:xmp` (no rating), rate it, ⇧⌘E | Written; `xmp:Rating` is added to the second Description, never the `xmpMM` one | | |
| 5.15 | Set a rating to `0x3` or `3e0` | *Skipped: rating "0x3" is not a whole number from -1 to 5*, like 5.3 | ✅ | `0x3`: red *Skipped: rating "0x3" is not a…*; file untouched |

## 6. Copy tagged files

Give folder **A** a mix: rejects, keepers, 2–5 stars, unrated. Destination:
`$TEST/Copy` (empty it between runs: `rm -rf "$TEST/Copy"/*`).

| # | Step | Expected | Result | Notes |
| --- | --- | --- | --- | --- |
| 6.1 | ⇧⌘C, Tagged files, **Dry run on**, Copy | rsync exit 0; output lists only files with ≥ 2 stars plus their sidecars; nothing in `Copy`. "sidecars written first" not shown | ✅ | rsync exit 0 · 5 RAW files · 5 sidecars; only ≥ 2★ listed; nothing copied; no "written first" |
| 6.2 | Dry run **off**, both sidecar toggles on, after changing one rating in the app | "1 sidecars written first"; `Copy` holds each ≥ 2★ RAW with its `.xmp` next to it; the new sidecar has the new rating | ✅ | "1 sidecars written first"; `DSC06876` (changed to 5★ in the app) copied with the new sidecar |
| 6.3 | Keepers and rejects | **Not** copied by "Tagged files" | ✅ | Keepers and rejects not in the list |
| 6.4 | By minimum rating 0 | Unrated, keepers and stars copied; rejects not | | |
| 6.5 | By minimum rating 4 | Only 4★ and 5★ | | |
| 6.6 | "Copy XMP sidecars" off | Only RAW files copied | | |
| 6.7 | "Write changed ratings…" off, with an unexported change | Sidecar copied with its **old** rating | | |
| 6.8 | Create a conflict (4.3) on a ≥ 2★ file, Copy with dry run off | "Copy stopped: 1 sidecars need a decision first (NAME)"; nothing copied; button opens Export | ✅ | "Copy stopped: 1 sidecars need a decision first (DSC07124.ARW)."; nothing copied and no sidecar written; the button opened Export |
| 6.9 | Same with an editor-only change (*sidecar newer*) | Also stops | | |
| 6.10 | No files match | "Nothing to copy…" | | |
| 6.11 | File names with spaces or non-ASCII (e.g. `Æ Ø Å.ARW`) | Copied correctly | | |
| 6.12 | Run the same copy twice | Second run copies nothing new (`--update`) | ✅ | Second run: "sent 420 bytes", nothing copied |
| 6.13 | Open `Copy` in the editor | Ratings shown match | | |

## 7. Multiple folders and state

| # | Step | Expected | Result | Notes |
| --- | --- | --- | --- | --- |
| 7.1 | `cp -R "$TEST/A" "$TEST/B"`, open **B** | Ratings in B are separate from A (B starts unrated); banner offers the sidecar ratings as a first-time import | ✅ | `~/XMPTest-B` (APFS clone): 0 rated; banner "9 photos have ratings in XMP sidecars. 9 can be imported." |
| 7.2 | Import in B, then reopen A | A's ratings and records unchanged | ✅ | Imported 9 in B; A's ratings identical before and after |
| 7.3 | `cat ~/Library/Application\ Support/RawCullXMP/xmp-exchange.json` | Records per folder; looks sensible | ✅ | `folders` keyed by path, each record a rating and a SHA-256 digest |
| 7.4 | Delete `xmp-exchange.json` only, reopen A | Behaves as a first exchange: equal ratings *Unchanged*, differing ones **Conflict**, no data lost | ✅ | No banner; export: 9 *Unchanged*, `DSC07119` *Skipped: no rating in app*. No differing ratings, so the Conflict case was not exercised. State file restored afterwards |

## 8. Larger shoot (optional)

| # | Step | Expected | Result | Notes |
| --- | --- | --- | --- | --- |
| 8.1 | Copy of a full shoot (500+ RAW), rate ~50, export | Preview opens in reasonable time (note seconds); export completes | | |
| 8.2 | Reopen | "Checking sidecars…" finishes quickly; UI stays responsive | | |
| 8.3 | Change ~50 ratings, ⇧⌘E, watch the sheet | A progress bar with the file count while planning, then while applying; a **Stop** button only while applying | | |
| 8.4 | Export again with ~50 changes, press **Stop** partway | Export stops between files and says how far it got; `ls -a` shows no `.tmp` files; the sidecars written so far have the new ratings, the rest are untouched | | |
| 8.5 | ⇧⌘E after 8.4 | Only the files not reached are listed to create or update; the stopped ones are *Unchanged* | | |
| 8.6 | Same as 8.4 with an import (change ratings in the editor first) | Import stops; ratings imported so far are kept in the app; ⇧⌘I again lists only the rest | | |

---

## Report

**Failures and oddities** (test #, what happened, expected, files attached):

1. **5.6, truncated sidecar is read as "no rating".** `DSC06795.xmp` cut to its
   first 700 bytes (ends inside `rdf:Description`, before `xmp:Rating`) is
   accepted by `XMPSidecarReader`: ImageIO parses the partial XML. Export
   skips it as *sidecar changed, import first*; import offers **Import
   unrated**, which would clear the app's 2★ on the strength of a corrupt file.
   Expected: a failure "The sidecar is not valid XMP: …" in both directions.
   The `malformed.xmp` fixture is cut after the first line, so the tests never
   met this case. Likely fix: check the bytes are well-formed XML (for
   example with `XMLParser`) before handing them to ImageIO, and add a
   truncated-DxO fixture.
   **Fixed 2026-12-05:** the reader parses the bytes with `XMLParser` before
   ImageIO and fails them with "The sidecar is not valid XMP: the XML is
   incomplete or not well-formed (line N)". New fixture
   `dxo-photolab-truncated.xmp`, with reader and planning tests in both
   directions. Retest 5.6 in the app.

**Editor notes** (how each editor showed rejects, keepers, whether it kept
other fields, whether it rewrote `MetadataDate`):

- Lightroom Classic:
- Capture One:
- DxO PhotoLab 9: shows a reject (`-1`) as 0 stars with no reject mark, but
  keeps `-1` in the file when it rewrites it. Shows the keeper (`1`) as 1 star.
  Clicking a star sets that rating; only the 0 key clears it. It rewrites the
  kit's minimal sidecars in its full format as soon as it shows them, even with
  no change, and creates a sidecar (`Rating 0`) for unrated files it shows.
  On rewrite it moves `xmp:Rating` after `xmp:MetadataDate`, adds
  `xmpMM:PreservedFileName`, keeps the old `xmp:MetadataDate` (never updates
  it), and rounded one `DateTimeOriginal` from `.537` to `.536`.

**Anything confusing in the previews or wording:**

- Status bar: uneven gap between the folder path and `· N photos` (fixed in `cd2ae0a`).
- Status bar: "N rated" counts rejects and keepers as rated.
- Banner: "1 photos have new ratings…" and copy: "1 sidecars written first",
  "1 sidecars need a decision first": singular forms missing.
- 5.10: the write error names the hidden temp file
  (`.DSC06876.xmp.<uuid>.tmp`) rather than the sidecar.
- Preview Action texts are cut off at the column width ("Skipped: app
  changed, export…", "Skipped: rating "2.5" is not a…"); no tooltip.
- Section 3: after the editor writes, RawCullXMP shows nothing new until the
  folder is reopened (⌘O); it only scans on open.
- Import preview shows a keeper as **Import 1★** (the plan said "Import 4★"
  etc.), while the result list says "Imported: Keeper". Consistent with the
  mapping table, but the two wordings differ.
- Setup: the example names `DSC06780` as the DxO-sidecar file, but the test copy
  had no sidecar for it, so it got a new sidecar instead of a patched one. The DxO
  files actually tested were `DSC06785`, `DSC06795`, `DSC06798`.

---

## Session 2026-12-05

Passed: 1.4, 1.6, 1.7, 2.1–2.3, 2.5–2.9 (again, with a second edit of a DxO
sidecar), 2.11, 2.12, 3.1, 3.3–3.8. 3.2 noted (DxO shows a reject as 0 stars).
The round trip with DxO PhotoLab 9 works: 9 ratings imported, the sidecar
DxO rewrote without changing its rating stayed *Unchanged*, and DxO 1★
imported as Keeper.

State left behind: `~/XMPTest` app ratings and sidecars agree (5 keepers,
4× 3★, `DSC07119` unrated).

Later the same morning Claude drove the app (a bundled copy of the debug
build) and simulated editor changes by editing sidecars as text: 2.4,
3.9, 3.10, 4.1–4.9, 4.11, 4.12, 5.1, 5.3, 5.4, 5.7, 5.8, 5.10–5.12, 5.15,
6.1–6.3, 6.8, 6.12 and 7.1–7.4 pass. **5.6 fails** (Failures, 1).

State left behind: `~/XMPTest` app ratings, sidecars and records agree
(`DSC06795` 2★, `06826` 3★, `06859` 4★, `06876` 5★, `07124` 4★, four
keepers, `07119` unrated). `~/XMPTest-B` is an APFS clone used for 7.x,
with its own ratings and records; delete it when no longer needed.

Still open: 3.11 (keyword-only change in DxO), 5.2, 5.5, 5.9, 5.13, 5.14,
6.4–6.7, 6.9–6.11, 6.13, and 8.x (needs a large shoot).

## Next steps (from 2026-12-04)

State at the end of the day: XMPSidecarKit `main` and `v1.0.0` at `7d4a714`
(tag moved from `75f4470`), RawCullXMP `main` at the commit that updated this
section. All review findings are fixed; unrating, editor fixtures, progress
and cancellation are done.

Done since the morning:

- Tests 1.3, 1.5 and 4.10 pass. For 4.10, `DSC06826` and `DSC06859` were
  cleared after the first export and exported again as `xmp:Rating="0"`; an
  import plan afterwards shows them *Unchanged*.
- The DxO sidecar `DSC06795.xmp`, after RawCull exported 5 stars into it,
  is now the fixture `dxo-photolab-kit-edited-5.xmp`, with tests: it differs
  from the DxO original only in the rating and the inserted
  `xmp:MetadataDate`, and a second edit replaces that date instead of adding
  another.

First thing: CI. The run for `75f4470` did not fail on the code; no macOS
runner picked up the job within 15 minutes. No run had started for `7d4a714`
yet. Check that one passes, and re-run if it is stuck again.

### XMPSidecarKit

1. **Let import read sidecars with an awkward rating form.** A rating the
   patch cannot change (`rdf:parseType="Resource"`) is skipped in both
   directions. Import only reads, so it could import it. Keep refusing a
   duplicated rating, since the right value is unclear.
2. **Make the toolkit name and error messages generic.** `x:xmptk` is
   hard-coded as `"XMPSidecarKit 1.0.0"`, and some errors say "RawCull does
   not change", which is wrong for other apps.
3. **Prune the state file.** Records are never removed and are keyed by
   folder path, so a moved folder or renamed volume loses its history.
4. **Small items:** add the RAW extensions `arq`, `gpr` and `raw`; add tests
   for the SwiftUI plan list.

### Needs Thomas

- Real sidecars from Lightroom Classic, Capture One and darktable to replace
  the reconstructed fixtures in `XMPSidecarKit/Tests/XMPSidecarKitTests/Fixtures`.

### RawCullXMP

- Manually test the progress bar while planning and applying, and Stop during
  an export (files done are kept, planning again carries on): 8.3–8.6.
  Unrating then exporting is done (4.10).
- Retest 5.6 in the app (fixed in XMPSidecarKit).
- Still open in the plan: see *Session 2026-12-05* above.
- Give the copy sheet a Stop button; the cancellation it needs is in place.

### Later

- Move the adapter into the RawCull app
  (`RawCull/Model/XMP/XMPExchangeAdapter.swift`), with RawCullXMP as the
  test bed.
