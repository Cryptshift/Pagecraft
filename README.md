# Pagecraft

Arrange an iPhone Home Screen from a Mac. Compare the original and draft side by side, swap apps or entire folders across pages, undo edits and inspect every changed position before deciding whether to apply.

**Experimental source release.** The default build is an offline playground. The separate USB build uses an undocumented device service that rewrites the entire Home Screen even for one swap. iOS can reject a request, move items or change widget settings. **Restore is untested and there is no restore command.** Keep a separate device backup and a visual record of your layout.

## Try the offline editor

Use a Mac with Xcode and its command-line tools selected. Run these commands from the project directory. The build uses the active Swift compiler in Swift 5 language mode. No package downloads or developer account are needed.

```sh
bash build.sh test
bash build.sh demo
open .build/demo/Pagecraft.app
```

1. Select an app or folder in **Draft**. Pick another tile to exchange positions. Use the arrows or page picker between selections to move across pages.
2. Open folders in **Baseline** to see their contents. Hover over a tile for details. Click a stack to cycle through its members when it has several.
3. Use **Undo** or **Reset draft** to experiment. **Review** lists changed positions, app identifiers, excluded inventory entries and the digest of the serialized request. Positions count items in page order, including each stack as one item.
4. The demo uses invented data and cannot connect to a device. Closing the window discards edits.

The editor swaps occupied slots. It keeps page counts, folder names, folder membership, internal order, the Dock and all widget slots fixed. It cannot create folders, change their contents, reposition widgets, add pages or edit free spaces. The four-column, six-row preview estimates placement. Live widget content, wallpaper, hidden pages, icon styling and gaps are outside its scope.

## Optional USB build

Requires local dynamic libraries and headers for libimobiledevice and libplist. See [dependency notices](NOTICE.md). The build expects a common prefix with include and lib directories. Set PREFIX for another installation. It does not install dependencies or embed them in the app.

```sh
bash build.sh device
open .build/device/Pagecraft.app
```

Both outputs are locally ad-hoc signed. Neither is notarized. The USB build also opens in sample mode. Only **Read iPhone** starts device access. Use one unlocked iPhone on a data cable and the normal Trust This Computer flow. Do not use a device you cannot risk reorganizing. Avoid installing apps or editing the Home Screen during review.

Read the phone, confirm its model and identifier suffix, then compare all pages and folder contents. Missing artwork falls back to initials. Reset any active draft before reading again. If you decide to proceed, open **Review**, inspect the changes and exclusions, type the displayed phrase containing the device suffix and request hash prefix, and choose **Back up and send once**. Keep the phone connected. Inspect the physical Home Screen afterward, including the Dock, widget settings and folder pages.

## What Apply checks

- Require a single USB device with matching Lockdown identity, model, OS and build. Reject unsupported layouts, missing visible apps, duplicate identifiers and unexpected folder or widget forms.
- Compare the reviewed baseline with fresh layout and inventory reads. The inventory includes both User and System entries. The exclusions are the installed identifiers absent from all visible slots, including folder pages. They are inferred from the returned inventory. An incomplete device response cannot be ruled out.
- Decode the exact serialized request and check its keys, Dock, pages and exclusions. Require a permutation of unchanged app and folder records with all widget metadata in place. The review expires after ten minutes.
- Save the raw layout response, device information, inventory, expected layout and request. Read back saved bytes. Check identity, inventory and layout again on the sending connection and save its raw response. Require a short final freshness window. The device service offers no atomic compare-and-swap.
- Create an exclusive pending marker, send the reviewed request once, then open two new read sessions, waiting three seconds before each. Compare identity, inventory and complete decoded layout, including metadata. Check the request against both results. Stop immediately on an error or mismatch. There is no automatic retry or rollback.

## Local data and uncertain outcomes

Apply stores private files in `~/Library/Application Support/Pagecraft/Reviews/` under a random review ID. Files may contain the full device identifier, inventory and private widget data. They are not encrypted by Pagecraft. They stay on disk until removed. Keep these files out of public issues and source control. The app has no analytics or remote service.

A pending marker blocks further sends if an attempt remains unresolved, including after a crash or short send. Stop, inspect the phone and preserve the evidence. Do not delete the marker to try again. A layout snapshot is not a device backup. Sending a raw read response back as a write is unsafe. Changes in metadata alone may fail strict verification even if icons look correct.

## Test status

The source was compiled on Apple silicon with macOS 27 and Swift 6.4. The synthetic tests render the draft, exercise cross-page swaps and reject malformed layouts, altered metadata, inventory drift, wrong identity, stale review, backup failure, partial send, replay and mismatched readbacks. The test binary uses a fake transport and has no USB bridge.

An earlier private prototype performed a two-icon swap and a larger reorganization on one iPhone with matching readbacks. The public Swift/C implementation is a separate adaptation. Its device path was compiled only. Hardware compatibility, recovery and restore have not been validated for this release. No iOS compatibility range is guaranteed.

## Contributing

Run the synthetic tests before submitting a patch. Use invented app names and reserved example identifiers. Never submit device captures, personal screenshots, app artwork, logs, backups or credentials. Prefer a small synthetic reproduction for layout bugs.

[MIT license for original code](LICENSE) · [Third-party notices](NOTICE.md)
