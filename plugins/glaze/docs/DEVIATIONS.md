# Deviations made during the initial port

During the initial port, Glaze matched the original GPUI (`gpui-pre` 0.3.10) and gpui-kit (0.8.1) exactly. This file lists the differences introduced at that time: fixes of defects proven to exist in the original's own output, and a few product decisions. Each one followed the procedure below.

Now that the port is done, Glaze evolves on its own. New changes are made directly in the code and are not documented here; this file stays as the record of the initial port, and the golden tests of glaze-golden keep checking these deviations.

The reference patches and declarations (`reference/deviations/`), the truths (`test/golden/`) and the captures (`docs/deviations/`) named below are in glaze-golden, the working repository of the port; the port paths (`runtime/src/glaze/...`, `tests/unit/...`) are in this plugin.

## Rules

A deviation is accepted only with all of the following:

1. **Proof in the original.** A render (or behaviour log) of the unmodified original that shows the defect, with a measurement. The unpatched renders of the affected scenarios are kept in `test/golden/gpui-original/` as that proof.
2. **The fix.** The smallest change that removes the defect without changing the intended look or behaviour. It is applied to the port (GPUI core and gpui-kit alike) and kept equivalent on both sides.
3. **A reference patch.** `reference/deviations/DEV-nnn.patch`, a unified diff against the pinned pristine sources (`gpui-kit/...` or `gpui-pre-<crate>-0.3.10/...`), applied by the reference harness so the port is still compared with the original, patched the same way.
4. **A declaration.** `reference/deviations/DEV-nnn.json`, machine readable: patched files and functions, port files, the scenarios the patch may affect with the allowed pixel regions and scene primitives, the original tests it intentionally changes (with the reason), and the defect metric checks.
5. **Validation.** `reference/verify-deviations.sh` passes (see "Safeguards"), the port matches the patched truth (`compare.js`, `compare-scene.js`) and the port side checks pass (`node reference/verify-deviations.js port`).
6. **Upstream status.** Whether the defect was reported or fixed upstream. When upstream fixes it in a version the port moves to, the deviation is removed.

The patches modify Apache-2.0 code (GPUI: Copyright Zed Industries, Inc.; gpui-kit: Copyright Longbridge). Patched files keep their license headers, every changed place carries a "Modified for Glaze (DEV-nnn)" comment, and the port files changed by a deviation say so in their header. See [NOTICE.md](../NOTICE.md).

## How it works

- `test/golden/gpui/` is the **patched truth**: what the port must match.
- `test/golden/gpui-original/` keeps the unpatched renders and dumps of the scenarios affected by at least one deviation (proof of each defect), and `MANIFEST.json`, the hashes of the verified truth of those scenarios.
- Every scenario that no deviation declares is byte identical (PNG and JSON) between the pristine and the patched builds; the safeguards check it on every run.
- `reference/apply-deviations.sh <mode>` copies the pristine sources (gpui-kit from `../gpui-kit`, the touched gpui-pre crates from the cargo registry) into `reference/vendor/<mode>/`, applies the patches of the mode (`pristine`, `only-DEV-nnn`, `patched`) and writes a harness manifest that uses them (`[patch.crates-io]` for gpui-pre crates, path dependencies for gpui-kit). The plain `reference/Cargo.toml` build stays the pristine original.

To add a deviation: see "Adding a deviation" in [reference/README.md](reference/README.md).

## Safeguards

A patch of the original must never bring another change that would then be taken as truth. `reference/verify-deviations.sh` enforces it and is mandatory before changing a patch or regenerating truths (it is the only supported way to regenerate the truth of a declared scenario: `--update-truths`). It fails on any of:

1. **Declared scope.** Each `DEV-nnn.json` lists the patched files and functions, and for each scenario it may affect: the pixel rectangles allowed to change (`pixels`, device pixels) and the scene primitives allowed to change (`scene`: a region and the primitive kinds; a primitive is declared when its bounds lie inside the region). Behaviour logs it may change are listed in `behaviours`, with the patterns of the log lines the patch may remove (`log_removed`): the patched log must be the pristine log minus such lines. A patch that changes what a step reports declares `log_changed` (from a given log line on, the lines matching its patterns may differ; every other line, the steps included, must stay identical). Between two GPUI dumps, a sprite's atlas tile (`tile`) is not compared: rasterizing other glyphs moves the tiles of the later ones without changing what is drawn (the pixels are compared on their own).
2. **Original against patched.** All scenarios and behaviour logs are rendered with the pristine and the patched builds. A scenario no deviation declares must be byte identical (PNG and JSON). In a declared scenario, every pixel outside the declared rectangles must be identical, and the scene dump must be identical once the declared primitives are removed from both. Any other difference fails, naming the deviation, the differing pixels (count, bounding box, samples) and primitives.
3. **Deviations alone and together.** Each patch is also built alone (`only-DEV-nnn`, pristine plus that patch) and checked against its own declaration, so two patches cannot hide each other's side effects. With several deviations, the full patched build must differ from the pristine one only inside the union of the declarations, and inside the regions declared by a single deviation it must equal that deviation's own build.
4. **Original test suites.** The original projects' own tests that cover the patched files (`reference/deviations/tests.json`: `cargo test -p gpui-component --lib`, gpui-kit's `ui` and `integration` tests; when a gpui-pre crate is patched, all the gpui-kit suites built against each mode's copy of the gpui-pre crates, since gpui-pre's own lib tests cannot be built from the published crate) run on the pristine and on the patched copies and must pass the same set of tests, except tests listed in a declaration's `tests_changed` with the reason.
5. **Patch hygiene.** Patches must apply to the pinned pristine sources without offset or fuzz; the patched copy must differ from the sources in exactly the files the patches name (a copy that differs otherwise, a stale or edited file, fails); every patch needs a declaration and an entry here naming both files, and every entry needs a patch; the size of each patch is reported. `node reference/verify-deviations.js static` (also run by `test/golden/run-golden.sh`) checks the bookkeeping and that the truth of every declared scenario is still the verified patched render (it fails if someone regenerated it with the pristine harness).
6. **Port side.** `node reference/verify-deviations.js port` runs each declared defect metric on the port capture and on the patched truth (must pass, so the fix cannot silently revert) and on the original render (must still show the defect), and checks that the port scene equals the original scene outside the declared primitives, with the same outer bounds of the changed element.

## Entries

### DEV-001: icon Badge ring lets the badge color leak around it

- **Component.** gpui-kit `Badge` with `.icon(...)` (`crates/component/src/badge.rs`, `impl RenderOnce for Badge`, `BadgeVariant::Icon` branch). Port: `runtime/src/glaze/kit/badge/Badge.hx` (`Badge.render`, `Icon` branch).
- **Defect.** The icon badge is a colored disc with `.border_1().border_color(theme.background)`: a ring in the page color that cuts the disc out of what lies below (the bell icon in the scenario). GPUI's `Style::paint` paints the background as one quad before the children and the border as another quad after them, both on the same outer edge, each antialiased on its own. An edge pixel with coverage `c` gets `ring * c + disc * c(1 - c) + below * (1 - c)^2` instead of `ring * c + below * (1 - c)`: a fringe of the disc color outside the ring.
- **Proof.** `test/golden/gpui-original/kit-badges-dark.png`, pixel (527, 42) is (26, 63, 39), green tinted, outside the ring that should only mix the page (10, 10, 10) and the white bell. Largest chroma (max minus min channel) of the pixels at 14.75 to 17 device pixels from the disc center (the ring and its outer edge, which should be achromatic): 37 in dark, 35 in light (`kit-badges-light.png`, (197, 232, 210) at the same pixel). The port had the same fringe.
- **Fix.** The ring is the padding of a disc in the page color, around an inner disc in the badge color: `.bg(theme.background).p(px(1.))` with a child `h_flex().size_full().justify_center().items_center().rounded_full_style(cx).bg(color).child(icon)`. Same layout (a 1px border and a 1px padding take the same room), same look (the inner disc edge sits where the inner border edge was), and no two shapes share an edge. A single quad with background and border is not possible from a gpui-kit element, since GPUI's `Div` always paints the border as a separate quad.
- **Reference patch.** `reference/deviations/DEV-001.patch` (gpui-kit, 1 file, +17 -3 lines), declaration `reference/deviations/DEV-001.json`.
- **Scope.** `kit-badges-dark`, `kit-badges-light`: pixels and primitives inside the badge bounds (520, 40, 32, 32). `story-badge` (the gallery page, added later): its two icon badges, (464, 802, 32, 32) and (592, 802, 32, 32), with the same change. The badge disc quad keeps its bounds; the border quad (order 5) is replaced by the inner disc quad (28 x 28 at 522, 42, order 4) and the icon sprite moves from order 4 to 5. 124 pixels change in each scenario. Every other scenario and behaviour log is byte identical.
- **Result.** Largest chroma around the ring: 0 on the patched truth and on the port (check threshold 4, original at least 20). The port matches the patched truth: `compare-scene.js` exact (272 primitives), `compare.js` within the documented SVG icon tolerance (the only differing pixels are the bell and check icons, lunasvg versus resvg).
- **Same pattern elsewhere.** gpui-kit `BubbleReactions` (`crates/component/src/bubble.rs`) draws its reaction pill with `.border_3().border_color(background).bg(muted)`, the same cutout. Not patched yet: bubble is not ported and no scenario renders it, so the defect is not proven there. To do when bubble is ported, with a scenario and a measurement.
- **Upstream.** Not reported yet.
- **Captures** (`node reference/deviation-captures.js DEV-001`; columns: original, patched original, port; x8):

  ![DEV-001 light](docs/deviations/DEV-001/icon-badge-light.png)
  ![DEV-001 dark](docs/deviations/DEV-001/icon-badge-dark.png)

### DEV-002: a rounded background no longer leaks through the edge of its opaque border

- **Component.** GPUI core: `Style::paint` (`gpui-pre` `src/style.rs`), used by every `Div` and `Canvas`. Port: `runtime/src/glaze/Style.hx` (`Style.paintBackground`, new `Style.backgroundUnderBorder`).
- **Defect.** `Style::paint` paints the background as one quad before the children and the border as another quad after them, both on the same outer edge and each antialiased on its own. On a rounded edge, a pixel with coverage `c` gets `border * c + background * c(1 - c) + below * (1 - c)^2` instead of `border * c + below * (1 - c)`: a fringe of the background color outside the border (the DEV-001 defect, in GPUI itself).
- **Proof.** Metric `edge-fringe` (largest distance, max channel, of an outer edge pixel of the corner arcs to the mix of the border color and the color 2.5 px further out): `kit-tooltips-light` Tooltip view (near black surface, light gray border, white page) 50 levels, pixel (267, 804) is (179, 179, 179) where the border/page mix allows (229..238); `kit-tooltips-dark` 45; `div-decorations` green card on the gradient 28 (top left and bottom right corners); `overflow-clip` card 9. Renders: `test/golden/gpui-original/<scenario>.png`.
- **Fix.** When the background is a solid color and the border is solid, opaque (color and element opacity), of one width on every side and the element is rounded, the background quad is inset by half the border width, rounded down to whole device pixels, and its corner radii are reduced by the same amount. Its antialiased edge then lies where the border is fully opaque, so the outer edge only mixes the border and what lies below. Everything else keeps the original bounds: translucent, dashed or uneven borders, gradients and patterns, square elements (their edges are on whole device pixels, no conflation), borders thinner than 2 device pixels (no room under them). Paint order, layout, children, shadows and hit testing do not change.
- **Reference patch.** `reference/deviations/DEV-002.patch` (gpui-pre, 1 file, +71 -2 lines), declaration `reference/deviations/DEV-002.json`.
- **Scope.** Generated from the pristine dumps by `reference/deviations/DEV-002-scope.js` (the rule of the patch applied to the pristine scene, never derived from the patched output; with `--with-others`, also to the renders of each other deviation alone, since DEV-002 applies to the elements they move or resize, such as the DEV-010 menus): 241 scenarios since the story gallery pages, the DEV-010 to DEV-015 scenes and DEV-016's `kit-input-scroll-follow` (was 158) (the 42 of the wave 1 to 5 components listed below, plus the wave 6 to 10 scenes with rounded bordered fields: inputs, textareas, number and OTP inputs, input groups, select, combobox, command palette, date and time pickers, color picker, form and settings, pagination, data table, light and dark, and their behaviour scripts), with `div-decorations`, `overflow-clip`, `kit-buttons`, `kit-button-states`, `kit-badges`, `kit-avatars`, `kit-checks`, `kit-toggles`, `kit-controls-script`, `kit-alerts`, `kit-text`, `kit-popovers`, `kit-tooltips`, `kit-overlays-script`, `kit-dialogs`, `kit-dialog-stack`, `kit-alert-dialogs`, `kit-modals-script`, `kit-notifications`, `kit-notifications-expanded`, `kit-dropdowns`, `kit-menus-script`, light and dark. Per element, the allowed primitive is its background quad only (rule on the element bounds with `edge_tolerance` the inset and `borderless`), and the allowed pixels are its four corner squares. GPUI's bounds tree gives a primitive the order 1 + the highest order of the earlier primitives it overlaps: a primitive whose clipped bounds touch only the outer band of such a background can get a lower order, and so can a primitive whose highest overlapped order came only from such a primitive (the focus ring strips of an OTP box, then the border strips of the box drawn over them). Those 173 primitives are declared `order_only` (every other field must stay equal). Every other scenario is byte identical.
- **Tests changed.** gpui-kit's `dialog::dialog::tests::closing_fades_the_dialog_surface` fails on the patched copy: its probe reads the quads whose bounds equal the dialog bounds within 1 device pixel, and under the 1px border at scale 2 the background is inset by exactly 1 device pixel, so it only finds the transparent border quad (alpha 0). The dialog still fades. The port's copy of the test accepts the inset background and passes. Declared in `tests_changed`.
- **Result.** `edge-fringe` on the patched truth and on the port: `kit-tooltips-light` 0, `kit-tooltips-dark` 0 (were 50 and 45), `div-decorations` 7 (was 28; the rest is the gradient below varying across 2.5 px), `overflow-clip` 1 (was 9).
- **Same pattern elsewhere, not fixed.** Elements outside the rule keep the fringe: the red card of `div-decorations` (border widths 2, 8, 16, 4, uneven radii), dashed borders (`example-hello-world`, `borders`; the dash gaps show the background on purpose, so an inset background would change the look), gradient backgrounds. Avatars in an `AvatarGroup` overlap their neighbours, so their edge metric is not meaningful; their pixels changed only in the corner squares.
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port):

  ![DEV-002 tooltip light](docs/deviations/DEV-002/tooltip-light.png)
  ![DEV-002 tooltip dark](docs/deviations/DEV-002/tooltip-dark.png)
  ![DEV-002 div-decorations](docs/deviations/DEV-002/div-decorations-card.png)
  ![DEV-002 overflow-clip](docs/deviations/DEV-002/overflow-clip-corner.png)

### DEV-003: an icon Button with a dropdown caret no longer clips its caret

- **Component.** gpui-kit `Button` (`crates/component/src/button/button.rs`, `impl RenderOnce for Button`, icon button sizing). Port: `runtime/src/glaze/kit/button/Button.hx` (`Button.render`).
- **Defect.** A button without label nor children is sized as a square of its icon size (`size_6` for `small()`), even when `dropdown_caret(true)` adds a caret after the icon: the caret is laid out outside the square and clipped by the content's `overflow_hidden`.
- **Proof.** `kit-buttons-light` and `-dark`, row 6, last button (`i-caret-only`, ghost, small, Ellipsis icon): the button is 48 x 48 device pixels (710..758), the caret sprite is at 746..774, so only a sliver of it shows. Metric `ink-deficit` on the place of the caret in the fixed layout (762, 432, 28, 48): 0 ink pixels of the 40 required (deficit 40).
- **Fix.** An icon with a dropdown caret is sized like a normal button (the `else` branch: `h_6().px_2()` for small), the way gpui-kit already sizes a label with a caret. A caret alone (the DropdownButton's caret half) keeps the square.
- **Reference patch.** `reference/deviations/DEV-003.patch` (gpui-kit, 1 file, +6 -1 lines), declaration `reference/deviations/DEV-003.json`.
- **Scope.** `kit-buttons-light`, `kit-buttons-dark`: pixels and quads and sprites inside (690, 420, 130, 72); 248 pixels change in each. Every other scenario is byte identical (no other scenario renders an icon button with a caret).
- **Result.** `ink-deficit` 0 on the patched truth and on the port (62 ink pixels in light), 40 on the original. The button is 96 device pixels wide (710..806) and shows the whole caret.
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port; x6):

  ![DEV-003 light](docs/deviations/DEV-003/caret-only-light.png)
  ![DEV-003 dark](docs/deviations/DEV-003/caret-only-dark.png)

### DEV-004: Infer sizing of a horizontal VirtualList takes the known height

- **Component.** gpui-base `VirtualList` (`crates/base/src/virtual_list.rs`, `request_layout`, `ListSizingBehavior::Infer` measure, horizontal axis), re-exported by gpui-component. Port: `runtime/src/glaze/kit/base/VirtualList.hx` (`VirtualList.requestLayout`).
- **Defect.** On the horizontal axis the measure sets `size.height = known_dimensions.width.unwrap_or(...)`: a list with a known width and no known height becomes as high as it is wide, whatever the available height.
- **Proof.** New scenario `kit-virtual-list-infer-light` / `-dark` (`reference/src/kit_scenes4.rs`, `test/golden/src/KitScenarios4.hx`): two `h_virtual_list(...).with_sizing_behavior(Infer).w(...).h_auto()` (the list is `size_full` by default) of widths 120 and 300 in a row 100 px high with `items_start`. The original makes them 120 and 300 px high, overflowing the row. Metric `ink-count` (pixels of the list background below the row, region (26, 230, 864, 400)): 246240.
- **Fix.** Read `known_dimensions.height` (as the vertical axis does for its height): the lists take the definite available height of the row, 98 px.
- **Reference patch.** `reference/deviations/DEV-004.patch` (gpui-kit, 1 file, +3 -1 lines), declaration `reference/deviations/DEV-004.json`.
- **Scope.** `kit-virtual-list-infer-light`, `-dark` only: the two list quads and their items (whose content mask is the list bounds), and the pixels below the row. Every other scenario is byte identical (no other scenario uses `Infer` on a horizontal list).
- **Result.** `ink-count` 0 on the patched truth and on the port.
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port; x0.5, nearest):

  ![DEV-004 light](docs/deviations/DEV-004/infer-light.png)
  ![DEV-004 dark](docs/deviations/DEV-004/infer-dark.png)

### DEV-005: a disabled solid Secondary Button fades like the other neutral variants

- **Component.** gpui-kit `ButtonVariant::disabled` (`crates/component/src/button/button.rs`). Port: `runtime/src/glaze/kit/button/Button.hx` (`ButtonVariantTools.disabled`).
- **Defect.** The disabled style of a solid Secondary button uses `button_secondary.background.opacity(1.5)` for its background and `button_secondary.opacity(1.5)` for its border. `opacity` clamps its factor to 1, so the call has no effect: the disabled button keeps the enabled background, and only its label fades.
- **Proof.** Scenario `kit-button-states-light` / `-dark` (`reference/src/kit_scenes3.rs`: each solid variant enabled, then disabled). The disabled Secondary background is (229, 229, 229) in light and (38, 38, 38) in dark, exactly the enabled one, while every other variant fades. Metric `page-contrast` (largest channel distance between the fill at (196, 56) and the page at (180, 56)): 26 in light, 28 in dark, the same as the enabled button.
- **Decision.** The intended value is not known (1.5 is not a valid factor). The owner chose 0.5 on 2026-10-29: gpui-kit fades the colored variants to 0.15 and the neutral ones (Default, every outline button) to 0.5, and Secondary is a neutral gray. 0.15 makes the light gray almost vanish on the page ((251, 251, 251) in light).
- **Fix.** `opacity(0.5)` for the background and the border of a disabled solid Secondary button: (242, 242, 242) in light, (24, 24, 24) in dark.
- **Reference patch.** `reference/deviations/DEV-005.patch` (gpui-kit, 1 file, +4 -2 lines), declaration `reference/deviations/DEV-005.json`.
- **Scope.** `kit-button-states-light`, `-dark`: the background quad of the disabled Secondary button and its pixels, (186, 22, 160, 68). No other scenario renders a disabled solid Secondary button.
- **Result.** `page-contrast` on the patched truth and on the port: 13 in light, 14 in dark (were 26 and 28).
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port; x2):

  ![DEV-005 light](docs/deviations/DEV-005/disabled-secondary-light.png)
  ![DEV-005 dark](docs/deviations/DEV-005/disabled-secondary-dark.png)

### DEV-006: Combobox shows its localized default placeholder, not the raw key

- **Component.** gpui-kit `ComboboxState::default_trigger_body` (`crates/component/src/combobox.rs`). Port: `runtime/src/glaze/kit/combobox/ComboboxState.hx` (`ComboboxState.defaultTriggerBody`).
- **Defect.** An unset placeholder falls back to `t!("Combobox.placeholder")`, but `locales/ui.yml` names the key `ComboBox.placeholder` (as `ComboBox.search_placeholder` and `ComboBox.empty`, which the same file reads correctly). `rust_i18n` returns a missing key as is, so the trigger shows "Combobox.placeholder".
- **Proof.** `test/golden/gpui-original/kit-combobox-light.png`, slot L0: the trigger reads "Combobox.placeholder" (glyphs from x 47 to 354). Metric `ink-count` (placeholder ink past the end of "Please select", region (232, 40, 130, 36)): 960 in `kit-combobox-light`, `-dark`, `kit-combobox-mouse` and `kit-combobox-search-typing`.
- **Fix.** Read `ComboBox.placeholder`: "Please select" (and its translations), like Select.
- **Reference patch.** `reference/deviations/DEV-006.patch` (gpui-kit, 1 file, +3 -1 lines), declaration `reference/deviations/DEV-006.json`.
- **Scope.** The placeholder glyphs of the first combobox in `kit-combobox-light`, `-dark`, `kit-combobox-search-typing` (40, 36, 330, 40) and `kit-combobox-mouse` (540, 36, 330, 40): about 3440 pixels each. Every other scenario is byte identical. The other glyphs of these dumps keep their bounds and content but take other atlas tiles (`tile` is not compared between two GPUI dumps, see "Safeguards").
- **Result.** `ink-count` 0 on the patched truth and on the port (960 on the original).
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port; x2):

  ![DEV-006 light](docs/deviations/DEV-006/placeholder-light.png)
  ![DEV-006 dark](docs/deviations/DEV-006/placeholder-dark.png)

### DEV-007: the NumberInput placeholder is used

- **Component.** gpui-kit `NumberInput` (`crates/component/src/input/number_input.rs`, `impl RenderOnce for NumberInput`). Port: `runtime/src/glaze/kit/input/NumberInput.hx` (`NumberInput.render`).
- **Defect.** `NumberInput::placeholder` stores its text in a field that `render` never reads, so the placeholder never shows.
- **Proof.** `test/golden/gpui-original/kit-number-otp-light.png`: the empty NumberInput at (12, 12) 238 x 32 built with `.placeholder("Quantity")` shows no text. Metric `ink-deficit` (ink in the middle of the field (200, 36, 124, 44), 100 pixels required): 100 (no ink) in light and dark.
- **Fix.** `render` passes a non-empty placeholder to the input state (`set_placeholder`, only when it differs, since it notifies), as Command and List do for their query inputs. Without a placeholder on the element, the state keeps its own.
- **Reference patch.** `reference/deviations/DEV-007.patch` (gpui-kit, 1 file, +10 lines), declaration `reference/deviations/DEV-007.json`.
- **Scope.** `kit-number-otp-light`, `-dark`: the placeholder glyphs (200, 36, 124, 44), 1032 pixels. Every other scenario is byte identical.
- **Result.** `ink-deficit` 0 on the patched truth and on the port (876 ink pixels: the muted, centered "Quantity").
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port; x2):

  ![DEV-007 light](docs/deviations/DEV-007/placeholder-light.png)
  ![DEV-007 dark](docs/deviations/DEV-007/placeholder-dark.png)

### DEV-008: Accordion on_toggle_click is reported by the item that toggled

- **Component.** gpui-kit `Accordion` (`crates/component/src/accordion.rs`, `impl RenderOnce for Accordion`). Port: `runtime/src/glaze/kit/accordion/Accordion.hx` (`Accordion.render`).
- **Defect.** The group callback is an `on_click` on the accordion root: it fires for any click inside it (the content of an open item, a disabled item) and reports the open list unchanged.
- **Proof.** `test/golden/gpui-original/kit-accordion-script.json`: the click on the disabled "Locked" item logs `toggle []` while the open list stays `[]`. Metric `unchanged-events` (toggle reports in a step that leaves the open list as it was): 1.
- **Fix.** Each item's own toggle callback (only set on enabled items) updates the open list, then calls the group callback with it. The root `on_click` is gone. The list still comes from a `HashSet` (its order is not specified; the scene sorts it).
- **Reference patch.** `reference/deviations/DEV-008.patch` (gpui-kit, 1 file, +11 -11 lines), declaration `reference/deviations/DEV-008.json`.
- **Scope.** Behaviour log of `kit-accordion-script` only (declared in `behaviours`: the patched log is the original minus the `toggle [...]` line of that click). Its render, its dump and every other scenario are byte identical.
- **Result.** `unchanged-events` 0 on the patched truth and on the port.
- **Upstream.** Not reported yet.
- **Captures** (log excerpts, columns: original, patched original, port):

  ![DEV-008 log](docs/deviations/DEV-008/toggle-log.png)

### DEV-009: InputEvent::Change only when the value changed

- **Component.** gpui-base `InputBaseState::replace_text_in_range` (`crates/base/src/input/base/state.rs`, single-line path). Port: `runtime/src/glaze/kit/base/input/InputBaseState.hx` (`InputBaseState.replaceTextInRange`).
- **Defect.** The single-line path emits `InputEvent::Change` at its end whatever happened to the text: a newline typed in a single-line input (dropped by the normalization), a character rejected by the mask, or an IME commit of the text already marked all report a change of a value that did not change.
- **Proof.** Behaviour logs of the original (`test/golden/gpui-original/`): `kit-input-typing`, `event A Change` after `enter` and `shift-enter` with the value unchanged; `kit-input-ime`, 2 such events; `kit-input-mask`, field B logs 10 Change events for the 10 typed characters of which the mask keeps 7, field C 15 for 14 changes. Metrics: `unchanged-events` 2 (typing) and 2 (IME); `log-count` 10 (B) and 15 (C).
- **Fix.** Emit `Change` only when the text differs from the text before the edit (`self.text != old_text`). Everything else (history, cursor, highlighter, `on_text_typed`) is unchanged (the port no longer has gpui-kit's code editor, so the highlighter and `on_text_typed` are not called by Input and Textarea).
- **Reference patch.** `reference/deviations/DEV-009.patch` (gpui-kit, 1 file, +4 -1 lines), declaration `reference/deviations/DEV-009.json`.
- **Scope.** Behaviour logs of `kit-input-typing`, `kit-input-ime` and `kit-input-mask` (declared in `behaviours`: only `event X Change` lines are removed). Their renders and every other scenario are byte identical. gpui-kit's own test suites pass the same tests on the pristine and patched copies.
- **Result.** On the patched truth and on the port: `unchanged-events` 0 and 0, `log-count` 7 (B) and 14 (C).
- **Upstream.** Not reported yet.
- **Captures** (log excerpts, columns: original, patched original, port):

  ![DEV-009 typing](docs/deviations/DEV-009/typing-enter-log.png)
  ![DEV-009 mask](docs/deviations/DEV-009/mask-log.png)

### DEV-010: Select and Combobox with a width size and place their menu from the trigger

- **Component.** gpui-kit `SelectState` and `ComboboxState` (`crates/component/src/select.rs`, `crates/component/src/combobox.rs`, `impl Render`). Port: `runtime/src/glaze/kit/select/SelectState.hx`, `runtime/src/glaze/kit/combobox/ComboboxState.hx` (`render`).
- **Defect.** The style given to the element (`.w(px(160.))`) goes to the trigger, but the menu (`menu_width` Auto) is sized and placed from the bounds of the `relative()` wrapper around the trigger, measured with `on_prepaint`. The wrapper is a block child of a `size_full()` div, so it spans the parent. Combobox also tests a press against those bounds in `dismiss`, so a press right of the trigger counted as a press on it.
- **Proof.** `kit-select-width-light` / `-dark` and the new scene `kit-combobox-width-light` / `-dark` (`reference/src/kit_scenes6_combobox.rs`, `test/golden/src/KitScenarios6Combobox.hx`: the same layout with a Combobox): a 976 device pixels wide menu under a 320 device pixels wide trigger. Metric `ink-count` (menu pixels right of the trigger, region (400, 104, 600, 310), delta 8): 36052 and 36068 (Select), 36052 and 36068 (Combobox).
- **Fix.** The wrapper measures its first child, the trigger, with GPUI's `Div::on_children_prepainted` (the child's layout bounds: its border box) instead of itself with `on_prepaint`. Moving the `on_prepaint` canvas into the trigger would measure its padding box (an absolute child is laid out inside the 1 px border): 1 px off in place and 2 px narrower. With the fix the menu is exactly as wide as the trigger and starts at its left edge (both 320 device pixels at x 24). The `ElementExt` import, no longer used, is dropped.
- **Reference patch.** `reference/deviations/DEV-010.patch` (gpui-kit, 2 files, +24 -6 lines), declaration `reference/deviations/DEV-010.json`.
- **Scope.** `kit-select-width` and `kit-combobox-width`, light and dark: the menu primitives (shadows, quads, sprites) and pixels in (0, 94, 1024, 360). Every other scenario is byte identical. The menu has a rounded opaque border, so DEV-002 insets its background: DEV-002's scope generator now also applies its rule to the renders of the other deviations alone (`--with-others`), so the corners of the menu at its new size are declared too.
- **Result.** `ink-count` 0 on the patched truth and on the port.
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port; x0.5):

  ![DEV-010 select light](docs/deviations/DEV-010/select-width-light.png)
  ![DEV-010 select dark](docs/deviations/DEV-010/select-width-dark.png)
  ![DEV-010 combobox light](docs/deviations/DEV-010/combobox-width-light.png)

### DEV-011: the ColorPicker trigger and tooltip show the rounded hex

- **Component.** gpui-kit `ColorPicker` (`crates/component/src/color_picker.rs`: `impl RenderOnce for ColorPicker`, tooltip title; `ColorPickerButton::render_field`, hex text). Port: `runtime/src/glaze/kit/colorpicker/ColorPicker.hx` (`ColorPicker.render`, `ColorPickerButton.renderField`, new `ColorPicker.displayHex`).
- **Defect.** The trigger and its tooltip format the color with `Colorize::to_hex`, which truncates the channels, while the hex field of the popup uses gpui-base's `hex_string`, which rounds them: the same teal reads `#28A3A3` on the trigger and `#29A3A3` in the field.
- **Proof.** `test/golden/gpui-original/kit-color-picker-light.png` (ColorSelect triggers of the right column) and `kit-color-picker-select-light.png`: `#28A3A3`; the field of `kit-color-picker-script` reads `#29A3A3` for the same value. Metric `ink-count` (the lower left bowl of the third character, an 8 where the rounded hex has a 9, region (630, 58, 3, 2), or (130, 58, 3, 2) in the select scene, delta 64): 6 in each of the four renders.
- **Fix.** A private `display_hex` with the rounding of `hex_string` (duplicated: gpui-base keeps it private) formats the trigger text and the tooltip title. `Colorize::to_hex` is unchanged: it is a theme API whose own tests assert truncated values, and it also builds element ids.
- **Reference patch.** `reference/deviations/DEV-011.patch` (gpui-kit, 1 file, +26 -2 lines), declaration `reference/deviations/DEV-011.json`.
- **Scope.** `kit-color-picker-light`, `-dark` (the hex glyphs of the right column, (580, 40, 180, 545)) and `kit-color-picker-select-light`, `-dark` ((110, 40, 120, 30)): pixels and glyph sprites. The glyphs keep their bounds (an 8 and a 9 are as wide), only their atlas tiles change; the translucent value reads `#E052A780` instead of `#E051A77F`. Every other scenario is byte identical (the script's log formats the value with `to_hex` itself).
- **Result.** `ink-count` 0 on the patched truth and on the port.
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port; x3):

  ![DEV-011 light](docs/deviations/DEV-011/hex-light.png)
  ![DEV-011 dark](docs/deviations/DEV-011/hex-dark.png)

### DEV-012: the Calendar year page follows the current year

- **Component.** gpui-base `CalendarState` (`crates/base/src/calendar.rs`). Port: `runtime/src/glaze/kit/base/Calendar.hx` (`CalendarState`).
- **Defect.** The year view shows the page of `year_page`, which is computed only when the year range is set (`apply_year_range`), from the current year at that time. `set_date` / `apply_date`, `prev_month` / `next_month` across a year and `select_year` change the current year but never the page: with `year_range(2000, 2026)` set while the current year is still the wall clock's (outside the range, so page 0), a date in 2025 opens the year view on 2000 to 2019, without the selected year.
- **Proof.** New scene `kit-calendar-year-page-light` / `-dark` (`reference/src/kit_scenes6_time.rs`, `test/golden/src/KitScenarios6Time.hx`): two year views with `year_range(2000, 2026)`, one with the date 2025-03-14, one with 2019-12-10 moved to January 2020 by `next_month`. The original shows 2000 to 2019 in both. Metric `ink-count` (years of a third and fourth row, regions (40, 310, 440, 110) and (544, 310, 440, 110), delta 32): 4886 and 4886 in light, 4884 and 4884 in dark.
- **Fix.** One private `sync_year_page` (the page lookup of `apply_year_range`, which now calls it) called wherever `current_year` changes: `apply_date`, `prev_month` and `next_month` when they cross a year, `select_year`. Paging by the user (`prev_year_page`, `next_year_page`) is kept until the current year changes.
- **Reference patch.** `reference/deviations/DEV-012.patch` (gpui-kit, 1 file, +10 lines), declaration `reference/deviations/DEV-012.json`.
- **Scope.** `kit-calendar-year-page-light`, `-dark`: the two calendars (0, 0, 1024, 560). `kit-calendar-script`: its render, log and primitives are unchanged (its year view already pages to 2020 to 2025 before picking 2021), only the atlas tiles of the glyphs move (the first year view rasterizes other years); declared with no region. Every other scenario is byte identical.
- **Result.** `ink-count` 0 on the patched truth and on the port: both calendars show 2020 to 2025.
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port; x0.5):

  ![DEV-012 light](docs/deviations/DEV-012/year-page-light.png)
  ![DEV-012 dark](docs/deviations/DEV-012/year-page-dark.png)

### DEV-013: an icon-only Tab keeps its intended width

- **Component.** gpui-kit `Tab` (`crates/component/src/tab/tab.rs`, `impl RenderOnce for Tab`, inner box of an icon-only tab). Port: `runtime/src/glaze/kit/tab/Tab.hx` (`Tab.render`).
- **Defect.** The inner box of every tab gets `flex_1()` (grow 1, basis 0), and an icon-only one also `w(inner_height * 1.25)`. In the tab, which sizes to its content, the zero basis wins: the box shrinks to the icon and the width is ignored.
- **Proof.** `test/golden/gpui-original/kit-tabs-content-light.png`: the selected Segmented icon tab's indicator is 16 px wide instead of 30, and the icon tabs of the bar and of the small Outline row are crowded. Metric `ink-deficit` (the fourth icon of the Segmented icon bar where 30 px tabs put it, region (236, 136, 34, 34), 100 ink pixels required): 100 in light and dark.
- **Fix.** `flex_none()` on the inner box of an icon-only tab, so the 1.25 ratio applies (30 px for a Segmented tab of the default size). Labelled tabs are unchanged.
- **Reference patch.** `reference/deviations/DEV-013.patch` (gpui-kit, 1 file, +4 lines), declaration `reference/deviations/DEV-013.json`.
- **Scope.** `kit-tabs-content-light`, `-dark`: the tab bars of the left column (16, 116, 270, 550). Every other scenario is byte identical.
- **Result.** `ink-deficit` 0 on the patched truth and on the port.
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port):

  ![DEV-013 light](docs/deviations/DEV-013/icon-tabs-light.png)
  ![DEV-013 dark](docs/deviations/DEV-013/icon-tabs-dark.png)

### DEV-014: no sliding indicator under a disabled selected Tab

- **Component.** gpui-kit `TabBar` and `Tab` (`crates/component/src/tab/tab_bar.rs`, `impl RenderOnce for TabBar`; `crates/component/src/tab/tab.rs`, `impl RenderOnce for Tab`). Port: `runtime/src/glaze/kit/tab/TabBar.hx`, `runtime/src/glaze/kit/tab/Tab.hx` (`render`).
- **Defect.** The TabBar draws its sliding indicator under the selected tab even when that tab is disabled. A disabled selected Pill tab then shows the full strength indicator under its own 0.5 primary background, against the comment in `Tab::render` ("a disabled-selected tab keeps its dimmed styling instead of the full-strength indicator color"); a disabled selected Segmented tab shows the raised indicator and loses its own inner background (made transparent for every tab while the indicator is active); a disabled selected Underline tab hides the indicator under its own gray bottom border.
- **Proof.** `test/golden/gpui-original/kit-tabs-light.png`, right column (disabled selected tabs). Metric `page-contrast` (the Pill fill at (890, 247) against the page at (860, 247)): 232 in light, 240 in dark (the black or white indicator).
- **Fix.** The TabBar does not draw its indicator when the selected tab is disabled, and such a tab keeps its own inner background, so it paints its own selected style from `TabVariant::disabled(selected = true)` in every variant: Pill a 0.5 primary fill, Segmented a plain background box without shadow, Underline its gray bottom border. Enabled tabs are unchanged.
- **Reference patch.** `reference/deviations/DEV-014.patch` (gpui-kit, 2 files, +15 -1 lines), declaration `reference/deviations/DEV-014.json`.
- **Scope.** `kit-tabs-light`, `-dark`: the right column (800, 200, 190, 300). Every other scenario is byte identical.
- **Result.** `page-contrast` on the patched truth and on the port: 116 in light, 120 in dark.
- **Upstream.** Not reported yet.
- **Captures** (columns: original, patched original, port; x2):

  ![DEV-014 light](docs/deviations/DEV-014/disabled-selected-light.png)
  ![DEV-014 dark](docs/deviations/DEV-014/disabled-selected-dark.png)

### DEV-015: typing over a selection undoes in one step

- **Component.** gpui-base input (`crates/base/src/input/base/state.rs`, `InputBaseState::push_history`; `crates/base/src/input/base/undo_manager.rs`, `is_adjacent`). Port: `runtime/src/glaze/kit/base/input/InputBaseState.hx` (`pushHistory`), `runtime/src/glaze/kit/base/input/UndoManager.hx` (`isAdjacent`).
- **Defect.** A character typed over the selection is recorded as an `Atomic` edit, and an atomic transaction ends coalescing, so the typing that follows is a separate undo step: "new" typed over "one to" undoes to "n", then to "one to". macOS text fields (and TextEdit, VS Code) undo the replacement and the typing that follows at once. The owner chose the single undo on 2026-10-31.
- **Proof.** Behaviour log `test/golden/gpui-original/kit-input-undo.json`: after `> type "new"` over the selected "one to", the first `> key cmd-z` leaves `A value="n"`. Metric `log-count` (state lines `A value="n"`): 1.
- **Fix.** In `push_history`, an unlabelled edit that replaces exactly the selection with one character (no line break) is a `Typing` edit, recorded after a coalescing boundary (`break_transaction_coalescing`): it starts a new typing run, and nothing ends it. In `is_adjacent`, a `Typing` change may follow a change that replaced text (the merge of a run already keeps the replaced text and its range, so undo restores it). Pastes, cuts, multi-character IME commits and multi-cursor edits keep their intent.
- **Reference patch.** `reference/deviations/DEV-015.patch` (gpui-kit, 2 files, +18 -2 lines), declaration `reference/deviations/DEV-015.json`.
- **Scope.** Behaviour log of `kit-input-undo` (declared with `log_changed`: from `> type "new"` on, the `A value=` and `event A Change` lines may differ; the steps and everything before stay identical), and its final render (one undo less: the field text and caret, (40, 30, 770, 50)). Every other scenario is byte identical. `verify-deviations.js` gained the `log_changed` rule for this.
- **Tests changed.** gpui-kit's `input::state::tests::test_undo_manager_selected_replacement_is_atomic` asserts the two-step undo (X typed over a selected b, then z: undo to "aXc", then "abc"); on the patched copy the first undo gives "abc". Declared in `tests_changed`. Every other test of the gpui-kit suites passes the same on both copies (@TESTS@). The port's copy of that test asserts the one-step undo.
- **Result.** `log-count` 0 on the patched truth and on the port: the first undo restores "one to" with its selection.
- **Upstream.** Not reported yet.
- **Captures** (log excerpts, columns: original, patched original, port):

  ![DEV-015 log](docs/deviations/DEV-015/undo-log.png)

### DEV-016: an input that only moved does not notify its view

- **Component.** gpui-base input (`crates/base/src/input/base/element.rs`, `impl Element for TextElement`, `paint`, and a new `only_moved`). Port: `runtime/src/glaze/kit/base/input/TextElement.hx` (`TextElement.paint`, new `TextElement.onlyMoved`).
- **Defect.** At the end of `paint`, the input stores its geometry in its state (`last_bounds`, `input_bounds`, `last_layout` with the caret bounds, `scroll_size`) and calls `cx.notify()` when any of it changed (`element.rs:3519-3539`). These are window positions, so a scrolled page changes them on every frame for every input it shows. A notify sent during a draw requests no frame (`WindowInvalidator::invalidate_view`, `window.rs:178`): it marks the input view and all its ancestors dirty, and the next frame, whatever causes it, renders them again instead of reusing them from the view cache. The owner chose on 2026-11-01 to drop that notify when only the position changed, as long as rendering, caret, selection, completion popup and IME stay as expected.
- **What the notify serves.** Each consumer of that geometry, read from the code:
  - The input's own render and layout read only sizes: the scrollbar (`scroll_size`, the input size), auto grow (`last_layout`), the wrap width (`set_input_bounds` notifies on its own when the width changes), the resize reveal of the caret (`layout_cursors`, size and line height). A move changes none of them.
  - The caret, the selection and the search matches are laid out in `prepaint` from the current bounds and painted in the same frame.
  - The completion and code action menus of gpui-kit's code editor are placed in their deferred prepaint from `prepaint_caret_geometry`, stashed by the input's prepaint of the same frame (`caret_anchored.rs`): current position without a re-render.
  - The IME: the window registers `ElementInputHandler::new(bounds, state)` in every `paint`, and `bounds_for_range` reads `last_bounds` when the platform asks (gpui-kit never calls `invalidate_character_coordinates`). Mouse selection, touch handles, auto scroll and the context menu read `last_bounds` and `input_bounds` when the event comes.
  - The hover and diagnostic popovers of gpui-kit's code editor (`hover_popover.rs`, `Popover::request_layout`) read `range_to_bounds`, which adds `last_bounds.origin`, while they lay out: in a frame where the input moved, they use the position of the previous paint, and only the next frame (the one the notify dirties the views for) places them at the input. These keep gpui-kit's behaviour: the input still notifies when it moved while a hover or diagnostic popover is shown.
  - Code outside gpui-kit that reads `cursor_layout()`, `text_bounds()`, `input_bounds()` or `range_to_bounds()` while it renders gets the moved position on its next render instead of a forced one. gpui-kit itself has no such reader besides the two popovers (its tests do it after a draw).
- **Proof.** New scenario `kit-input-scroll-follow` (`reference/src/kit_scenes13_input_scroll.rs`, `test/golden/src/KitScenarios13InputScroll.hx`): a page with a cached sidebar view S and a scrolled column of cached field views (F1: Input A, F2: Input B, F3: Textarea C; until 2026-11-10 an Editor C with a completion provider, replaced when Glaze's code editor became Cityscape, the truths rendered again by the reference), their renders logged during the scroll phases (since 2026-11-02 the log also covers the opening and the focus clicks, identical on the original, the truth and the port), driven without refresh like `view-cache`. Three phases scroll the page by wheel steps while A shows IME marked text, B a selection and C its caret after typing (its open completion menu with the code editor). After each scroll a frame caused by S alone (`> notify S`) renders F1, F2 and F3 again in the original. Metric `log-count-in-steps` (lines `F1 render` to `F3 render` inside the `> notify S` steps): 18 on the original. Bench `gallery-input-scroll` (the gallery's Input page, 40 inputs, a 30 px wheel step per frame), cached mode: the input views are dirty on every frame.
- **Fix.** `paint` still stores the whole geometry; it skips the notify when the geometry only moved: same size of the text bounds and of the input bounds, same scroll size and line height, the text bounds and the caret at the same offset from the input bounds (within 0.01 px, the float rounding of a translation), and no hover or diagnostic popover shown. Any other change notifies as before (resize, caret or text moved inside the input, inner scroll, first paint). Since 2026-11-10 the port has no code editor (Glaze's code editor is Cityscape), so its side has no popover condition; the reference patch keeps it, gpui-kit still has its editor.
- **Reference patch.** `reference/deviations/DEV-016.patch` (gpui-kit, 1 file, +48 -1 lines), declaration `reference/deviations/DEV-016.json`.
- **Scope.** Behaviour log of `kit-input-scroll-follow` only (declared in `behaviours`: the patched log is the original minus 18 `F1 render` to `F3 render` lines). Every state line is identical: page scroll, input bounds, caret, IME bounds (`bounds_for_range` of the marked range), selection bounds (and the completion popup origin with the code editor), after every step. Its render and scene dump and every other scenario and behaviour log are byte identical in the original and the patched builds (the deviation shows only in the number of renders). The scenario joins DEV-002's generated scope (the input backgrounds under their 1 px borders). gpui-kit's own test suites pass the same tests on both copies (no test asserts the notify of a moved input).
- **Result.** `log-count-in-steps` 0 on the patched truth and on the port. Bench `gallery-input-scroll`, cached mode (the app's mode), 200 frames, median of 3 runs, median / p99 frame time in ms: node 5.85 / 10.65 before, 3.04 / 5.92 after; native default build 4.62 / 7.22 before, 2.94 / 4.40 after (9.6 to 6.2 MB allocated per frame, 5200 to 4742 counted objects). Views rendered per frame stay 40: the port's default view caching still renders a view that moved, but in prepaint over its retained layout nodes, where a dirty view rendered and was laid out again. Full render mode unchanged (node 5.7 / 10.3, native 4.5 / 6.6).
- **Tests.** Port: `InputMoveNotifyTest` (`tests/unit/src/tests/kit/`): the input views are not rendered again after a scroll (fails without the fix), they are after a resize; carets, IME bounds and selection bounds move with the field over scroll steps, and every frame equals the frame of a window rendering every view. (Its cases of the code editor, a shown hover popover and the completion popup, left with the editor.)
- **Upstream.** Not reported yet.
- **Captures** (log excerpts and the final frame, columns: original, patched original, port):

  ![DEV-016 log](docs/deviations/DEV-016/render-log.png)
  ![DEV-016 frame](docs/deviations/DEV-016/scrolled-fields.png)

### DEV-017: a number field asks the web virtual keyboard for a numeric keypad

- **Component.** GPUI core `TextInputConfiguration` (`gpui-pre` `src/platform.rs`, new field `input_mode` and enum `TextInputMode`), GPUI's web platform (`gpui-pre-web` `src/ime_mirror.rs`, `ImeMirror::apply_configuration` and `set_virtual_keyboard_enabled`) and gpui-base input (`crates/base/src/input/base/state.rs`, `InputBaseState::text_input_configuration`, new `number_input_mode`). Port: `runtime/src/glaze/TextInputConfiguration.hx` (`inputMode`, `TextInputMode`), `runtime/src/glaze/kit/base/input/InputBaseState.hx` (`textInputConfiguration`, new `numberInputMode`), `runtime/src/glaze/TextInputBridge.hx` (`applyConfiguration`, new `sendConfiguration`). No Ceramic change: `Input.setTextEditingConfiguration` already takes the input mode (touch lot 2).
- **Defect.** On a touch device in a browser, every text field opens the full text keyboard, NumberInput included: GPUI's `TextInputConfiguration` has no input mode and its web platform sets the hidden field's `inputmode` to `text` whenever the virtual keyboard is enabled (`ime_mirror.rs:222`, `set_virtual_keyboard_enabled`). Typing a number then needs a switch to the symbols layer of the keyboard. Decided by the owner on 2026-11-02 (a change of behaviour without a render: the reference harness renders natively, where the input mode does not exist).
- **What a number field accepts.** NumberInput sets a number mask on its state when it renders (`ensure_number_mask`, `MaskPattern::Number { separator: None, fraction: None }`, unless the app chose a mask). The mask accepts digits, one leading sign (`+` or `-`), one `.` and the group separator (`mask_pattern.rs` `is_valid`); a `pattern` or `validate` check of the app can only narrow that. The value may be negative unless `min` is 0 or more (`min` clamps on blur and on steps, so a negative value typed in such a field never stays). The fraction is dropped only when the mask has a group separator and `fraction` 0 (`mask`: without a separator the text is kept as typed, whatever `fraction` says).
- **Fix.** `text_input_configuration` gives an input mode from what the field accepts: `Text` unless the input is single-line with a number mask and a `min` of 0 or more; then `Numeric` when the mask has a group separator and `fraction` 0; otherwise `Decimal`, unless the mask groups digits with `,` or `.` (`Text`, see below). iOS's numeric and decimal keypads have no minus sign, so a field that may hold a negative value (no `min`, which is NumberInput's default, or a negative one) keeps `Text`. The web platform stores the mode and sets it as `inputmode` instead of `text` (a suppressed keyboard, `none`, stays suppressed until a tap enables it). Every other input (plain, masked by a pattern, password, textarea) keeps `Text`, and so does a plain `Input` with a `min` but no number mask. A plain `Input` given a number mask by the app accepts the same text as a NumberInput and gets the same mode. In the port, the tapped field's configuration is applied inside the tap, before the keyboard opens (`GlazeInput.textEditingTapFilter`, touch lot 2), so the keyboard opens with the field's keypad; in GPUI's web platform the configuration follows at the next draw.
- **Reference patch.** `reference/deviations/DEV-017.patch` (gpui-pre, gpui-pre-web and gpui-kit, 3 files, +74 -3 lines), declaration `reference/deviations/DEV-017.json`. The gpui-pre-web part is only compiled for wasm, which the reference harness does not build: it is checked by reading.
- **Scope.** None: no render, scene dump or behaviour log changes (the configuration is not part of any scenario). Every scenario and behaviour log is byte identical in the original and the patched builds, and no golden truth moved. gpui-kit's own test suites pass the same tests on both copies (`text_input_configuration_follows_the_input` compares with `..Default::default()`, which includes the new field).
- **Tests.** Port: `NumberInputKeyboardTest` (`tests/unit/src/tests/kit/`, 9 tests): the configuration of NumberInputs without `min` and with a negative `min` (`Text`), with `min` 0 (`Decimal`, also with a space group separator and with fraction 0 but no separator), integers (a `,` or `.` group separator and fraction 0: `Numeric`), decimal fields grouped with `,` or `.` (`Text`), plain inputs (`Text`); the input mode that reaches Ceramic when each field gets focus (grouped fields included) and when its `min` changes later, and when a tap on a field opens the keyboard (`decimal`, `numeric`, `text`).
- **Decimal separator of the keypad (with DEV-018, owner's decision 2026-11-03).** iOS shows the decimal keypad with the separator of the device's region (`,` in many regions). DEV-018 makes the comma a decimal separator in a number mask, except when the mask groups digits with `,` or `.`, where the comma keeps its meaning of group separator. A decimal field grouping with `,` or `.` would get from that keypad a comma it reads as grouping and no other way to enter decimals, so it asks for `Text` instead of `Decimal`. Integer fields (`fraction` 0 with a group separator) keep `Numeric`: they take no decimal. The patch inlines the test on the separator (`matches!(separator, Some(',') | Some('.'))`) so that DEV-017 builds alone; the port uses `MaskPatternTools.commaIsDecimal` (DEV-018), the same rule.
- **Upstream.** Not reported yet.

### DEV-018: a number field takes the comma as a decimal separator

- **Component.** gpui-base input masks (`crates/base/src/input/base/mask_pattern.rs`, `MaskPattern::is_valid` and `MaskPattern::mask` for `Number`, new `comma_is_decimal`), used by every NumberInput (which sets the number mask, see DEV-017). Port: `runtime/src/glaze/kit/base/input/MaskPattern.hx` (`MaskPatternTools.isValid`, `MaskPatternTools.mask`, new `MaskPatternTools.commaIsDecimal`).
- **Defect.** A number mask takes only `.` as the decimal separator (`is_valid` splits the text on `.` and rejects any other character but digits, a leading sign and the group separator). iOS's decimal keypad, which DEV-017 asks for, shows the decimal separator of the device's region: `,` in regions that write decimals with a comma. There a user cannot enter a decimal from that keypad at all, the comma is refused. Decided by the owner on 2026-11-02, with DEV-017 (a change of behaviour without a render: the reference harness types no comma into a number field).
- **The group separator.** gpui-kit's number mask has an optional group separator (`Number { separator, fraction }`): `mask` removes it and regroups the integer part by three, `is_valid` accepts it anywhere in the integer part. With a `,` group separator a typed comma already has a meaning (it is dropped and the digits regrouped: `1234,5` gives `12,345`), and reading it as a decimal point would change what an existing app's users get. A `.` group separator makes `.` both the group and the decimal separator, a mask that is already ambiguous in gpui-kit. Rule kept: **the comma is a decimal separator only when the mask's group separator is neither `,` nor `.`** (no group separator, NumberInput's default, or a space). With a `,` or `.` group separator nothing changes.
- **Fix.** In the number mask, when the comma is a decimal separator, `is_valid` reads each comma as a dot and `mask` turns each comma into a dot. Typing and pasting both go through `replace_text_in_range`, which validates the whole pending text with `is_valid` and then stores `mask` of it, so they behave the same: `1,5` gives the value `1.5` (same length, the caret stays after the typed character), and a second decimal separator is refused whatever its form (`1,5` then `,` or `.`, a pasted `1,2,3` or `1,2.3`). The full-width comma (U+FF0C) is already normalized to `,` by gpui-kit, so it becomes a dot too. Integer fields (a `,` group separator with `fraction` 0, DEV-017's `numeric` keypad) are unchanged.
- **Where.** The change sits in the mask (what the mask accepts and how it formats), not in `InputState::normalize_input`, which would also see the separator: DEV-015 and DEV-017 add lines to `state.rs` above that function, so a patch there would not apply without offset in the cumulative build (`apply-deviations.sh` refuses offsets). Consequences of that choice, all limited to the comma: an app's `pattern` or `validate` check sees the text before the mask, with the comma (a check that requires a dot keeps refusing the comma, as before); marked IME text is validated but not masked until it is committed through a replacement, like gpui-kit's regrouping.
- **Behaviour that changes beyond typing.** A pasted `1,234` in a field without group separator was refused; it now gives `1.234` (the meaning of a lone comma depends on the region, and the decimal reading is the one the decimal keypad produces). A `default_value` with commas is kept as given (gpui-kit does not mask default values) and is masked at the first edit.
- **Reference patch.** `reference/deviations/DEV-018.patch` (gpui-kit, 1 file, +27 -0 lines), declaration `reference/deviations/DEV-018.json`.
- **Scope.** None: no render, scene dump or behaviour log changes (no scenario types a comma into a number mask without a `,` group separator; `kit-input-mask` types into a `,` grouped field, unchanged). Every scenario and behaviour log is byte identical in the original and the patched builds; no golden truth moved.
- **Tests changed.** gpui-kit's `input::state::tests::test_number_input_escape_invalid_text` uses `1,234` as a text the mask rejects: it is now the valid 1.234, so its first edit gives `1.23` where it expects `1,23`. Declared in `tests_changed`. The port's copy (`InputStateTest.testNumberInputEscapeInvalidText`) asserts `1.23` and checks the escape of an invalid default value with `1,2,34`, invalid on both sides.
- **Tests.** Port: `NumberDecimalCommaTest` (`tests/unit/src/tests/kit/`, 8 tests): typing `1`, `,`, `5` and `1,5` gives `1.5` with the caret after it; a space group separator (`1234,5` gives `1 234.5`); a `,` group separator keeps gpui-kit's meaning (`1234,5` gives `12,345`, pasted `1,234` stays `1,234`); paste (`3,25` gives `3.25`); a second decimal separator refused when typed (`,` or `.`) and pasted (`1,2,3`, `1,2.3`); integer field unchanged; inputs without a number mask keep the comma; the mask rules themselves.
- **Interaction with DEV-017.** A decimal field grouping with `,` or `.` cannot take decimals from a comma region's decimal keypad (the comma is its group separator), so DEV-017 gives it the text keyboard (owner's decision 2026-11-03); `decimal` stays for the fields where this deviation makes the comma a decimal separator, and integer fields keep `numeric`.
- **Upstream.** Not reported yet.

### DEV-019: saving and opening files in a browser

- **Component.** GPUI's web platform (`gpui-pre-web` `src/platform.rs`, `WebPlatform::prompt_for_new_path` and `prompt_for_paths`, new `save_download`, `read_picked_file`, `open_file_chooser`; `src/gpui_web.rs` exports; `Cargo.toml` web-sys features) and gpui-kit's story (`crates/story/src/stories/data_table_story.rs`, `dump_csv` and `write_csv`). Port: Ceramic's browser files (`ceramic.BrowserFiles`, new; `ceramic.Files` on browser paths; `ceramic.Dialogs.chooseNewPath` and `choosePaths` in a browser, dialogs plugin), `runtime/src/glaze/platform/CeramicPlatformOperations.hx` (documentation: its prompts already go through `ceramic.Dialogs`), `samples/story/shared/story/stories/DataTableStory.hx` (`downloadDir`).
- **Defect.** GPUI's web platform fails both path prompts ("prompt_for_new_path is not supported on the web", "prompt_for_paths is not supported on the web"), and the gallery's data table story stops before even asking (`dirs::download_dir()` is `None` on wasm): its "Export CSV" button does nothing in a browser, and an app cannot let the user open a file. A page has no file system, but browsers can save data as a download and let the user pick files. Approved by the owner on 2026-11-03 as a deviation (no render: no scenario clicks a prompt).
- **Fix: saving.** `prompt_for_new_path` answers at once a download path, `download:<suggested name>` (folders and characters file names cannot hold dropped, `download` when nothing is left): a page cannot choose the folder, the browser does (its downloads folder, or its own dialog when the user asked for one). Writing that path starts a browser download of the data: a Blob behind a temporary `<a download="name">` that is clicked and removed (the object URL is revoked after a minute). Rust: `gpui_web::save_download(path, bytes)`, which the story calls on wasm after writing the CSV to memory. Port: `ceramic.Files.saveContent` and `saveBytes` recognize the download path (`ceramic.BrowserFiles.download`), so the story's `writeCsv` is unchanged; only `downloadDir` gives an empty folder on the web instead of stopping. No user gesture is needed: the download starts when the data is written, after the prompt (browsers may ask the user before a page downloads several files in a row). Nothing can be read back from a download path.
- **Fix: opening.** `prompt_for_paths` opens the browser's file chooser: an `<input type="file">`, `multiple` when asked, a folder chooser (`webkitdirectory`) when `directories` is asked (files or folders, never both: `can_select_mixed_files_and_dirs` stays false). The chosen files are read into memory (`File.arrayBuffer`) before the prompt answers their picked paths, `picked:<n>/<name>` (`<n>` counts the picks, so two picks never collide), or for folders the picked folders `picked:<n>/<folder>` with their files under them (`webkitRelativePath`). Rust: `gpui_web::read_picked_file(path)`. Port: `ceramic.Files.getContent`, `getBytes`, `getSize`, `exists`, `isDirectory` and `getFlatDirectory` read picked paths synchronously; `BrowserFiles.forget` releases them. Cancelling answers no paths: the input's `cancel` event; Ceramic also treats the page getting the focus back without a `change` within a second as a cancellation, for browsers without that event.
- **User gesture.** Browsers open a file chooser only during a user gesture (transient activation: a click, a tap or a key press, for a few seconds after it). GPUI dispatches the DOM event to the app in the next frame, still within that window, so a prompt asked from a click or key handler opens the chooser (checked in headless Chromium below). A prompt asked outside of one would be ignored by the browser and never answer: where the browser has `navigator.userActivation`, its `isActive` is checked first and the prompt fails at once with an error ("the browser opens a file chooser only during a user gesture"), which apps already handle like a platform without dialogs (the story treats a failed prompt as cancelled). Unlike the web keyboard (touch lot 2, focused inside the DOM handler through `textEditingTapFilter`), no synchronous path is needed: the save side needs no gesture at all, and the open side runs within the activation window.
- **Reference patch.** `reference/deviations/DEV-019.patch` (gpui-pre-web and gpui-kit, 4 files, +262 -10 lines), declaration `reference/deviations/DEV-019.json`. The gpui-pre-web code and the wasm branch of the story are only compiled for wasm, which the reference harness does not build: they are checked by reading (web-sys 0.3.104 API).
- **Scope.** None: no render, scene dump or behaviour log changes (no scenario calls a path prompt; the native build of the story is unchanged). Every scenario and behaviour log is byte identical in the original and the patched builds; no golden truth moved. gpui-kit's suites pass the same tests on both copies.
- **Tests.** Port: `BrowserFilesTest` (`tests/unit/src/tests/`, 5 tests on the headless backend, downloads caught by `BrowserFiles.downloadHandler` and the browser's answers played by `Dialogs.handler`): download path names, writing a download path downloads (name, content, MIME type), picked files and folders read through `Files` and forgotten, the story's flow (save prompt then write gives the download), the open prompt's picked paths and its failure outside a gesture. `PlatformOperationsTest.testCeramicPromptFailsWhereNoDialogExists` now applies to the headless backend only. Browser check in headless Chromium (`tests/web-files/check.sh`, Playwright, no window): a Ceramic web app with the dialogs plugin; a click saves through `chooseNewPath` and `Files.saveContent` (the `download` event gives the file name and content), a click opens the chooser (the `filechooser` event; `setInputFiles` with two files, then a folder) and the app reads the picked paths, and a prompt outside of a gesture fails without opening a chooser.
- **Upstream.** Not reported yet.

### DEV-020: scrollbars show on hover by default on every platform

- **Component.** gpui-kit's theme setup (`crates/component/src/theme/mod.rs`, `init`). Port: `runtime/src/glaze/kit/theme/Theme.hx` (`Theme.init`). Ceramic's `screen.autoHideScrollbars` is unchanged, except that clay now reads the Windows setting (see below).
- **Behaviour of the original.** `theme::init` calls `Theme::sync_scrollbar_appearance`, which sets `Scrolling` (bars hidden until the content scrolls) when the platform says it auto hides scrollbars and `Hover` otherwise. The platform answers true on macOS with overlay scrollers (System Settings, Appearance, "Show scroll bars": "When scrolling", or "Automatically" with a trackpad, the usual default), in every browser (gpui-pre-web) and on Windows with "Automatically hide scroll bars" on (the default); false on Linux and on GPUI's test platform (`src/platform/test/platform.rs:781`). So a gpui-kit app gives most users bars that only appear once they scroll, with no hint that an area scrolls. Decided by the owner on 2026-11-05 (a change of default without a render: the reference harness runs on GPUI's test platform, which already gives `Hover`).
- **Fix.** `init` sets `Hover` on every platform (mac, Windows, Linux, web, Unity, headless) instead of syncing. `Hover` shows the bars while the pointer is over the scroll area and for the idle hold (2 s, `ScrollbarMotion` idle) after any scroll: a wheel anywhere in the viewport, a keyboard driven scroll or a programmatic one followed by a repaint (the scrollbar compares the offset at each prepaint). gpui-kit's own default stays `Scrolling` (`ScrollbarMode`'s default, `Theme::default`, a theme built without `init`): only `init` changes. An app that chose a mode keeps it (`Theme::set_scrollbar_mode` after `init`, the story gallery's saved mode).
- **Following the system (opt-in).** No new API: an app that wants the system setting calls GPUI's existing `Theme::sync_scrollbar_appearance(cx)` (port: `Theme.syncScrollbarAppearance(cx)`) after `init`, and then gets exactly gpui-kit's behaviour: `Scrolling` when `App::should_auto_hide_scrollbars` is true, `Hover` otherwise. Like gpui-kit, the setting is read when the call is made; a later change of the system setting is not followed (Ceramic emits `autoHideScrollbarsChange`, an app may call the sync again from it).
- **Windows.** GPUI's Windows platform reads `UISettings.AutoHideScrollBars` (WinRT) once. clay's `SDLRuntime.autoHideScrollbars` now does the same on Windows (`linc_sdl_system_windows.cpp`: `Windows.UI.ViewManagement.UISettings` through plain COM, `IUISettings5::get_AutoHideScrollBars`), with the registry value `HKCU\Control Panel\Accessibility\DynamicScrollbars` (non zero: auto hide) as a fallback and false when neither can be read. Written without a Windows machine: UNTESTED (the opt-in is the only place it matters).
- **Reference patch.** `reference/deviations/DEV-020.patch` (gpui-kit, 1 file, +4 -1 lines), declaration `reference/deviations/DEV-020.json`. No gpui-pre crate is patched.
- **Scope.** None: no render, scene dump or behaviour log changes. The reference harness runs on GPUI's test platform, whose `should_auto_hide_scrollbars` is false, so the truths already use `Hover`; every scenario and behaviour log is byte identical in the original and the patched builds and no golden truth moved. The port's golden runs in a browser, where the sync gave `Scrolling`: with `Hover` every capture stays identical (no scenario hovers a scroll area or shows a bar within its idle hold differently). gpui-kit's suites pass the same tests on both copies (their test platform gives `Hover` either way).
- **Tests.** Port: `PlatformAppearanceTest` (node and native mac): `Hover` after `Theme.init` with the Ceramic platform whatever the screen says (auto hide true and false) and on the test platform; the opt-in sync gives `Scrolling` for true and `Hover` for false, with `App.shouldAutoHideScrollbars` unchanged; natively on macOS `init` gives `Hover` whatever the system says and the sync follows the real scroller style (overlay: `Scrolling`, legacy: `Hover`); a mode set after `init` (`Always`) is kept. `StoryPlatformTest`: the gallery restores its saved mode over the default. `BaseScrollbarTest`: in `Hover` without the pointer over the bar, a wheel outside the bar strip, a keyboard driven scroll (`scrollToItem` then a notify) and a programmatic `setOffset` with a notify reveal the bar, which hides after the idle hold. Browser check: `port-scrollbar-default` in `test/golden/scenarios-port.txt` (`run-port-checks.sh`, validated by `check-port.js`): `Hover` after `init` and `Scrolling` after the opt-in sync in the browser.
- **Upstream.** Not reported (a choice of default, not a defect of gpui-kit).

### DEV-021: system notifications in a browser

- **Component.** GPUI's web platform (`gpui-pre-web` `src/platform.rs`: `WebPlatform::show_system_notification`, `dismiss_system_notification` and `on_system_notification_response`, new module `web_notifications`; `Cargo.toml` web-sys features). Port: `runtime/src/glaze/platform/CeramicPlatformOperations.hx` (the system notifications also in a browser, new `askAgainWhileNotDetermined`), with Ceramic's notifications plugin (`backend.notifications.NotificationsWeb.requestAuthorization`: the browser is asked only within a user gesture).
- **Defect.** gpui-pre-web implements none of the system notification methods of `Platform`, so their defaults do nothing: in a browser `App::show_system_notification` shows nothing, and gpui-kit's system delivery (`Notification::system()`, `in_app_and_system()`) silently loses the notifications it does not also show as toasts (the gallery's "System only" button does nothing). Browsers have a Notification API. Decided by the owner on 2026-11-05 (a change of behaviour without a render: no scenario posts a system notification, and the reference harness renders natively).
- **Fix: posting.** The notifications are the browser's Notification API: the title, the body and the tag (`new Notification(title, { body, tag })`). The browser replaces a notification with the same tag. `dismiss_system_notification` closes the notification this page showed with that tag (and drops a post still waiting for the permission, see below); a notification shown by an earlier load of the page cannot be closed (that needs a service worker).
- **Fix: permission.** Like GPUI's macOS platform, the first post asks the user (`Notification.requestPermission`) and the posts made while the answer is pending are posted when it comes (GPUI's macOS platform hands them to the system at once; a browser cannot hold them, so they are kept until the answer). Browsers ask only during a user gesture (transient activation: a click, a tap or a key press, for a few seconds after it; Safari and Firefox ignore or deny a request outside of one, Chromium shows a prompt it may quieten). The rule, the same in every browser: while the permission is not determined, a post within a gesture asks; a post outside of one (`navigator.userActivation.isActive` false where the browser has it) asks nobody and is dropped, like a post of an app without the permission. GPUI dispatches a click or a key in the next frame, within the activation window, so a post from a click or key handler asks (checked in headless Chromium, WebKit and Firefox below). The question stays open while nothing was decided: after a post outside of a gesture, or a prompt closed without a choice (the answer stays `default`), the next post asks again, where GPUI's macOS platform asks once per process (macOS itself asks once per app). Once granted, posts show at once, also outside of a gesture; once denied, nothing is asked again and posts are dropped. In the port, Ceramic's `Notifications.requestAuthorization` answers `NOT_DETERMINED` without asking the browser outside of a gesture, and `CeramicPlatformOperations` asks again on the next post when the answer is `NOT_DETERMINED` (`askAgainWhileNotDetermined`, true in a browser only: native targets keep GPUI's ask once).
- **Fix: response.** Action buttons need a service worker (`ServiceWorkerRegistration.showNotification` and its `notificationclick` event), which a plain page does not have: the notification shows without them, as GPUI documents for platforms that cannot display action buttons (`SystemNotification::actions`). A click on the notification is the response with no action id (a click on the body), the page gets the focus (`window.focus()`, the browser's default too) and the notification closes; the response reaches the callback on the foreground executor in Rust, at the start of the next frame in the port (like the native platforms). gpui-kit's `SystemNotificationRegistry` handles it like a click on the body on every platform: our tag prefix only, retract, activate the app and the window (both do nothing in a browser, like gpui-pre-web), close the toast, run `on_click` with a default click event. gpui-kit posts its system notifications without actions, so only an app posting actions itself loses them (its handler then gets the body response).
- **Not covered.** A response for a notification shown by an earlier load of the page (the click handlers are gone; a service worker could deliver it), notifications on mobile browsers that only show them from a service worker (`new Notification` throws: logged and dropped), `set_app_identity` (a page has no identity of its own: the browser shows its origin).
- **Reference patch.** `reference/deviations/DEV-021.patch` (gpui-pre-web, 2 files, +268 -0 lines), declaration `reference/deviations/DEV-021.json`. The gpui-pre-web code is only compiled for wasm, which the reference harness does not build: it was type checked on the host with web-sys 0.3.104 and a stand-in for the gpui types (no wasm target on this machine), and is otherwise checked by reading. The Cargo.toml hunk has one line of context so that it applies without offset with DEV-019, which adds a feature two lines below.
- **Scope.** None: no render, scene dump or behaviour log changes (no scenario posts a system notification; the golden project does not use the notifications plugin). Every scenario and behaviour log is byte identical in the original and the patched builds; no golden truth moved.
- **Tests.** Port: `SystemNotificationsTest` (`tests/unit/src/tests/`, on node with the recording backend of the plugin): the browser rule (an undecided answer leaves the question open, the next post asks again, the posts made while it is pending are posted, a later post goes straight through; denied is never asked again; a notification posted with actions answers a click with a null action id) and the native rule kept (asked once even when the answer is undecided). Browser check in headless Chromium (`tests/web-notifications/check.sh`, Playwright, no window): a GPUI app with the notifications plugin whose page's Notification API is replaced by a recorder (nothing reaches the system, nobody is asked): a post from a timer before any gesture asks nobody and shows nothing; a click asks within the gesture, a prompt closed without a choice shows nothing; the next click asks again and, allowed, shows both posts of the click; the same tag posted again, no action buttons, dismiss closes, a later post from a timer shows without asking; a click on the notification is the response `a1 null`, focuses the page and closes it. The same check also passes in Playwright's WebKit and Firefox. Ceramic: `tests/notifications/check-web.js` checks that a request outside of a gesture asks nobody.
- **Upstream.** Not reported yet.

### DEV-022: a resizable panel at exactly 100 px is not updated on every frame

- **Component.** gpui-base resizable (`crates/base/src/resizable/mod.rs`, `ResizableState::panel_size_changes`). Port: `runtime/src/glaze/kit/base/resizable/ResizableState.hx` (`ResizableState.panelSizeChanges`).
- **Defect.** Each panel reports its bounds from its prepaint, on every frame it is drawn (`panel.rs:379-392`): when `panel_size_changes` says something changed, it updates the state with `update_panel_size`, which ends with `cx.notify()` (`mod.rs:241`). `panel_size_changes` counts a stored size equal to `PANEL_MIN_SIZE` (100 px) as a change (`mod.rs:216`). That value is also the placeholder of a panel that was not measured yet (`sync_panels_count`, `mod.rs:186`), which `update_panel_size` replaces by the measured size (`mod.rs:235`). A panel really laid out at 100 px keeps that value, so on every frame the state is updated with the same values and notified again, once per such panel. Cases: a panel sized 100 px, a panel sized 99.99 px (clamped to the 100 px minimum of its size range), two panels at 100 px, a panel dragged to its minimum, a flexible panel laid out at 100 px. A panel at 100.5 px or clamped to its maximum is not affected. In GPUI a notify during a draw schedules no frame, and the state is not a view (`WindowInvalidator::invalidate_view`, `window.rs:178`, only records its id), so nothing is rendered again: the waste is an entity update and a notify per frame and per panel. In the port each of them also bumps the state's tracked `changes`; since port commit `34906ce` that write during a draw no longer schedules a frame either. Decided by the owner on 2026-11-07 (a change of behaviour without a render).
- **Proof.** A Rust experiment kept as `reference/deviations/DEV-022-proof.rs`, a test module run on a scratch copy of gpui-kit, pristine and patched (how to run it is in its header: append it to `crates/base/src/resizable/mod.rs` of the copy, then `cargo +1.98.0 test -p gpui-base --features test-support --lib dev022_proof -- --nocapture`). Each case lays out a horizontal group in 400 px beside a cached view that reads the state, settles it with three draws, draws 5 more frames and prints `panel_size_changes` for the panels' current bounds (true means that every prepaint updates and notifies the state). Pristine: true for the panel at 100 px (A), at 99.99 px (C), both panels at 100 px (E), the panel dragged to its minimum (F) and the flexible panel laid out at 100 px (G); false for 100.5 px (B), a panel clamped to its maximum of 200 px (D), 150 px (H) and a flexible panel laid out at 160 px (I). Patched: false in every case, with the same widths, stored sizes and `panel.size`; in both builds the group's view renders once per frame and the cached reader is not rendered again. Called directly on a state, a placeholder laid out at 160 px is a change once, adopts 160 px and is then no change, in both builds; laid out at 100 px it is a change once and adopts 100 px (`panel.size` `Some(100px)`), then stays a change in the pristine build only.
- **Fix.** The placeholder counts as a change only when `update_panel_size` would adopt another size: the measured size along the axis differs from `PANEL_MIN_SIZE`, or `panel.size` differs from it (a flexible panel first laid out at 100 px has no `panel.size` yet: it is a change once and adopts 100 px). The bounds, size range and fixed checks are unchanged, so a moved or resized panel still updates the state.
- **Reference patch.** `reference/deviations/DEV-022.patch` (gpui-kit, 1 file, +7 -1 lines), declaration `reference/deviations/DEV-022.json`.
- **Scope.** None: no render, scene dump or behaviour log changes. Every scenario and behaviour log is byte identical in the original and the patched builds; no golden truth moved. gpui-kit's own test suites pass the same tests on both copies.
- **Tests.** Port: `ResizableIdleTest` (`tests/unit/src/tests/kit/`, 11 tests, expected values from the patched Rust experiment): for the cases A to I, no update nor notify of the state over five draws after the layout settled (counted by its `changes`; without the fix one per frame and per panel at 100 px: 5, and 10 with two such panels), the widths, stored sizes and `panel.size`, `panelSizeChanges` false (it fails without the fix for A, C, E, F and G), no render nor draw while idle; on a state, a placeholder laid out at 160 px or 100 px is a change once, adopts that size, and is then no change.
- **Upstream.** Worth reporting to gpui-kit (a wasted update and notify per frame for a common size); not reported yet.

### DEV-023: scrollbars fade in place by default, without thumb growth, with an 8 pixel rounded thumb

- **Component.** gpui-kit's scrollbar motion (`crates/component/src/theme/mod.rs`, `scrollbar_motion` and the `SCROLLBAR_*` durations) and gpui-base's scrollbar (`crates/base/src/scrollbar.rs`, `VisibilityAnimation::sample` and `set_visible`, `Scrollbar::prepaint`). Port: `runtime/src/glaze/kit/base/ScrollbarAppearance.hx` (new: `ScrollbarAppearance`, `ScrollbarTransition`), `runtime/src/glaze/kit/base/Scrollbar.hx` (`VisibilityAnimation.slideOut`, `Scrollbar.appearance`, `prepaint`, `effectiveAppearance`, the default thumb width and radius in `styleForNormal`, `styleForHoveredBar`, `styleForHoveredThumb`, `styleForActive` and `resolveThumb`), `runtime/src/glaze/kit/base/theme/ScrollbarTheme.hx` (`withAppearance`, `appearance`), `runtime/src/glaze/kit/theme/Theme.hx` (`scrollbarAppearance`, `setScrollbarAppearance`, the projection in `baseTheme`), `runtime/src/glaze/kit/scroll/Scrollable.hx` (`scrollbarAppearance`), `runtime/src/glaze/kit/scroll/Scrollbar.hx` (re-exports); Cityscape `runtime/src/cityscape/view/ScrollbarLook.hx` (the editor thumbs, vertical and horizontal, in a band of their own take the appearance's width).
- **Behaviour of the original.** A gpui-kit scrollbar fades in over 300 ms (`SCROLLBAR_ENTER`, `theme/mod.rs:84`; in `Hover` mode, pointing at the hidden thumb also slides it in from the edge, `scrollbar_motion`, `theme/mod.rs:132-143`). Once the idle hold of 2 s ends it hides over 500 ms (`SCROLLBAR_EXIT`, `theme/mod.rs:86`), and while it fades it slides toward the edge by the width of its track: `set_visible` starts the position transition toward 0 with the opacity (`scrollbar.rs:435-474`), `sample` eases both in (`ease_in_cubic`, `scrollbar.rs:404-422`) and paint translates the bar and thumb by `visibility_translation` (`scrollbar.rs:477-484`, `:1614-1617`). The thumb grows from 6 to 8 px when the pointer is over it or drags it (`THUMB_WIDTH` and `THUMB_ACTIVE_WIDTH`, `scrollbar.rs:25,29`, used by `style_for_hovered_thumb` and `style_for_active`, animated over 300 ms by `SCROLLBAR_EXPAND`, `theme/mod.rs:88`); its radius is the theme's `radius` (`theme/mod.rs`, the `thumb`, `thumb_hover` and `thumb_active` styles; gpui-base's own `THUMB_RADIUS` is zero, `scrollbar.rs:26,30`), clamped to half the thumb by the paint. Decided by the owner on 2026-11-11: the slide while hiding and the width change on hover are unwanted by default (a change of behaviour without a defect: the default is a product choice). Decided by the owner on 2026-11-12: the default thumb is Loreline Writer's, wider than gpui-kit's (`loreline.css` `.scrollbar-themed`: an 8 px scrollbar, thumb radius 4; loreline-monaco `main.js`: an 8 px slider in a 10 px band, radius 4).
- **Change.** A Glaze setting, `ScrollbarAppearance`: a transition (`Fade`, `Instant` or `GpuiKit`), show and hide durations, and the thumb growth on or off. The default is `ScrollbarAppearance.fade()`: the bar fades in and out in place, linearly, over 0.12 s each way, and the thumb keeps its resting width and inset when hovered or dragged (its color still changes). The appearance also carries the thumb: `thumbWidth` (default 8 px; null for gpui-kit's 6 px, 8 when grown; with growth on, a set width grows by 2 px) and `thumbRadius` (default `FULL_RADIUS`, fully rounded: 4 px on an 8 px thumb; null for the theme's radius), with `withThumbWidth` and `withThumbRadius`. The width replaces gpui-base's `THUMB_WIDTH` and `THUMB_ACTIVE_WIDTH` at the bottom of the style cascade, so explicit `ScrollbarStyles` widths (a scrollbar's own, the kit theme's mobile thumb) still win; the radius comes after a scrollbar's own styles and before the theme's (which always sets the theme radius); a theme whose radius is zero still squares the thumb. The 16 px band (`Scrollbar.width()`, gpui-kit's `WIDTH`) and the 4 px inset are kept: Writer's thumb fills its 8 px scrollbar flush, the kit keeps its margins around the 8 px thumb (the same spacing rule as gpui-kit, whose grown thumb is 8 px in the same band). 0.12 s is close to Monaco's scrollbar fade in (`opacity 100ms linear`, `scrollbars.css` of monaco-editor 0.52.2; Monaco fades out over 800 ms) and shorter than the fades of overlay scrollbars on the platforms (a few hundred milliseconds): quick enough to read as appearing and disappearing, like Loreline Writer's scrollbars (an instant toggle of the opacity, `loreline.css`, `.scrollbar-themed`), while still soft. `Instant` shows and hides in one frame. `GpuiKit` (with growth on: `ScrollbarAppearance.gpuiKit()`) is exactly gpui-kit's behaviour: the same durations, choreography and easings as the motion projected by the kit theme (`Theme.scrollbarMotion`), and gpui-kit's thumb (no `thumbWidth` or `thumbRadius`). Global: the kit theme's `scrollbarAppearance` (`Theme.setScrollbarAppearance(appearance, cx)`, kept across theme changes), projected onto the Base theme (`ScrollbarTheme.withAppearance`); its startup value is `ScrollbarAppearance.defaultValue()`, which the define `glaze_scrollbar_appearance` (`fade`, `instant`, `gpuikit`) changes at compile time. Per scrollbar: `Scrollbar.appearance(appearance)`, and `Scrollable.scrollbarAppearance(appearance)` for the kit's scroll areas. Base without an appearance (a Base theme the kit did not project, as in gpui-base's own tests) keeps gpui-base's behaviour unchanged. Reduced motion and `Always` still snap, like gpui-kit.
- **Reference patch.** None: the original's behaviour is kept as the `GpuiKit` option, and the golden runs with it (the define `glaze_scrollbar_appearance: gpuikit` in `test/golden/ceramic.yml`, like `glaze_font_smoothing: thin`), so the port is compared with the unmodified gpui-kit and no truth changes.
- **Scope.** None in the golden (pixels, scene dumps and cache equivalence identical, in the default and the `glaze_inspector` and `glaze_bundled_emoji` variants). Without the define, the scenes that show a scrollbar would differ (the wider thumb, and while hidden, hovered or half hidden); applications see the new default.
- **Tests.** Port: `ScrollbarAppearanceTest` (`tests/unit/src/tests/kit/`, independent of the golden): the default is a 0.12 s fade without growth (kit theme and Base projection); the presets and builders (one value or separate show and hide durations, null giving back the transition's own); the `GpuiKit` preset gives exactly the motion the kit projects for every mode; the default fade starts transparent, reaches half its opacity halfway, linearly, both ways, with the bar and thumb at the same place (no slide in or out); no width change when the thumb is hovered or dragged (a drag still scrolls); configurable show and hide durations; `Instant` at full opacity in the frame it appears and gone in the frame the idle hold ends; `GpuiKit` fades in over 0.3 s, grows the hovered thumb to 8 px, slides out to the right with an ease-in fade over 0.5 s, and slides in when pointing at the hidden thumb in `Hover` mode; growth alone with the fade; the global setting changes at runtime and survives a theme change, null restores the default; `Always` and reduced motion snap; a scrollbar overrides the global setting both ways; a `Scrollable` paints its thumb at full alpha in the frame of a scroll with `instant()` and from transparent with the default fade; the in place fade out of `VisibilityAnimation`; the default thumb is 8 px, 4 px from the edge, fully rounded (4 px painted) in the 16 px band, 10 px when grown; the `gpuiKit()` preset keeps 6 px growing to 8 with the theme radius (3 px painted); thumb width and radius set globally (null giving back gpui-kit's width and the theme's radius, kept by the other builders, compared by `equals`) and per scrollbar both ways; explicit styles win over the appearance's thumb. `BaseScrollbarTest` (gpui-base's tests, no appearance) is unchanged. Cityscape keeps its scrollbar options: `scrollbar.verticalScrollbarSize` still sizes the band and `verticalSliderSize` the thumb, which no longer widens on hover by default; in a band of its own the editor's thumb (vertical and horizontal) takes the kit appearance's width, no wider than `verticalSliderSize` (`horizontalSliderSize`) (`cityscape.view.ScrollbarLook`; `HorizontalScrollTest`: 8 px, 2 px from the edge, in Monaco's 12 px horizontal band; `ScrollbarTrackTest.testTheThumbFollowsTheKitAppearanceWidth`: 8 px 1 px from the edge in loreline-monaco's 10 px band, 3 px in Monaco's 14 px default, 6 px with `gpuiKit()`); `HoverViewTest` and `SuggestViewTest` check the 8 px rounded widget thumb.
- **Upstream.** Not reported (a choice of default, not a defect of gpui-kit).

### DEV-024: the SlideDown dialog entrance moves from the first frame, whatever the dialog's size

- **Component.** gpui-kit dialog (`crates/component/src/dialog/dialog.rs`, `Dialog::render`, the `SlideDown` entrance, and `entrance.rs`, `EntranceSurface`). Port: `runtime/src/glaze/kit/dialog/Dialog.hx` (`render`), `runtime/src/glaze/kit/dialog/DialogEntrance.hx` (documentation of `SlideDown`).
- **Defect.** `SlideDown`, the default entrance of `Dialog` and `AlertDialog`, moves the positioner's anchor to `window_paddings.top + y * visibility` (`dialog.rs:910-917`), where `y` is the anchor's resting place: the middle of the viewport for a centered dialog (anchor `LeftCenter`), the top offset otherwise (anchor `TopLeft`, a tenth of the viewport by default). The positioner then keeps the surface below the top margin (`margin`, the theme's `lg` spacing). Early in the entrance the anchor is above that limit, so the surface waits against the margin until `y * visibility` passes it, and makes the whole travel in what is left of the curve. Measured on the port before the fix, 1000 by 800 window, frames every 10 ms of the 250 ms entrance, surface top in px: a centered dialog at 85 % of the height (680 px, resting at 60) stays at 16 for the first 160 ms, then moves 44 px in the last 90 ms (Loreline Writer's settings window: about 55 px); a dialog at the default top offset and 680 px high (resting at 80) stays at 16 for 20 ms; a short centered dialog stays for 10 ms. The stall then lurch reads as a jerky opening. Decided by the owner on 2026-11-15 (a defect of the motion, fixed in Glaze).
- **Fix.** The positioner keeps the resting anchor, and while the entrance runs (visibility below 1) the surface is wrapped in the `EntranceSurface` of `FadeSlide` with a travel without limit and the same top limit (`window_paddings.top + margin`): its top edge goes from the top limit to the resting place, `top = limit + (rest - limit) * visibility`, along the same curve (`cubic_bezier(1/3, 0.72, 2/3, 1)` over 250 ms), from the first frame to the last, for every size and placement. The start (the top limit) and the end (the resting place) are those of gpui-kit; a dialog that cannot move (its resting place is the top limit, for example in a window smaller than the dialog) only fades, as before. Closing mirrors the entrance. Paint, hit testing and the debug bounds follow the offset like `FadeSlide`. Once the entrance ends the element tree is the unchanged one.
- **Curves.** Surface top per 10 ms frame, before and after: short centered (resting at 352) `16 16 18 48 77 104 130 ...` becomes `16 44.5 71 97 121 144 165.5 ...`; tall centered (resting at 60) `16 x17, 23 32 40 46 51 55 58 59 60` becomes `16 19.5 23 26.5 29.5 32.5 35.5 38 ... 59.5 60`; short dialog at a 300 px top offset `16 25 49 72 ...` becomes `16 40 62.5 84.5 ...`; tall dialog at the default top offset (resting at 80) `16 16 16 19 25 ...` becomes `16 21.5 26.5 31.5 36 ...`; a 400 by 300 window with a dialog taller than it stays at 16 in both.
- **Reference patch.** `reference/deviations/DEV-024.patch` (gpui-kit, 1 file, the same change in `dialog.rs`), declaration `reference/deviations/DEV-024.json`.
- **Scope.** Only frames drawn during a `SlideDown` entrance or exit. The golden scenes capture dialogs once they settled: no render, scene dump or behaviour log changes.
- **Tests.** Port: `ComponentModalsTest.testSlideDownMovesTheTopEdgeAlongTheWholeCurve` (`tests/unit/src/tests/kit/`): for a short and a tall dialog, centered and with a top offset, and a window smaller than the dialog, the surface starts at the top limit, ends exactly at the place it has without an entrance, never moves up, moves on every frame until it rests (no frame waiting against the margin), and its first frame is on the entrance curve. It fails without the fix for the tall centered dialog (17 frames at the margin), the tall dialog at the default offset, and the first frame of every movable case.
- **Upstream.** Worth reporting to gpui-kit; not reported yet.

### DEV-025: a dialog opened while another one plays its exit does not step down, then jump up

- **Component.** gpui-kit dialog (`crates/component/src/dialog/dialog.rs`, `Dialog::render`, `layer_offset`; `crates/component/src/root.rs`, `dialog_layer`, which gives each dialog its index in `active_dialogs` as `layer_ix`). Port: `runtime/src/glaze/kit/dialog/Dialog.hx` (`render`, `openDialogsBelow`).
- **Defect.** A stacked dialog sits `layer_ix * 16` px lower than a first dialog (`dialog.rs:668`), and `layer_ix` is the dialog's index in `active_dialogs`, which keeps a closed dialog until its exit transition ends. Closing a dialog and opening another one in the same frame (an application switching from one window to another) gives the new dialog `layer_ix` 1: it enters 16 px lower than its place, with 16 px less height allowed, and when the leaving dialog unmounts (after the exit, 180 ms with `FadeSlide`) the new one jumps up 16 px in one frame. Measured in Loreline Writer (1280 by 800, 16 ms frames, surface top in px): switching from Settings to Text styles, the new window enters at 72, settles at 76 and stays there for 11 frames, then jumps to 60 when Settings unmounts; switching from Settings to About, 294.5 then 278.5.
- **Fix.** The 16 px step counts only the dialogs below that are still open (`!closing`). A dialog stacked over an open one keeps its step; a dialog opened while the one below leaves sits at the place of a first dialog for the whole switch. The leaving dialog keeps its own place (nothing open below it).
- **Reference patch.** `reference/deviations/DEV-025.patch` (gpui-kit, 1 file, `dialog.rs`: the step counts the dialogs below whose `closing` is false, read from `WindowState::read(window, cx).active_dialogs`), declaration `reference/deviations/DEV-025.json`.
- **Scope.** Only frames where a dialog is open above a dialog playing its exit. The golden scenes capture dialogs once they settled: no render, scene dump or behaviour log changes expected (not run).
- **Tests.** Port: `ComponentModalsTest.testADialogOpenedWhileAnotherLeavesDoesNotStepDown` (`tests/unit/src/tests/kit/`): a dialog opened in the frame where another one closes is drawn at the place of a first dialog on every frame of the switch and after. It fails without the fix (368 instead of 352 from the first frame).
- **Upstream.** Worth reporting to gpui-kit; not reported yet.

## Kit additions without upstream equivalent

Options and components added to the kit (`runtime/src/glaze/kit`) that gpui-kit does not have. They are not fixes of the original, so they have no reference patch and no declaration: each one keeps the behaviour and the rendering of gpui-kit by default, and the golden (pixels, scene dumps, cache equivalence) checks that the port still draws exactly what the original draws. `reference/verify-deviations.js` reads the `DEV-nnn` entries only. The port files changed by an addition say so in their header.

### KIT-001: Tab styling (the caller's style wins, tab tokens, a custom variant, a label width)

- **Component.** gpui-kit `Tab`, `TabBar`, `TabVariant` (`crates/component/src/tab/tab.rs`, `tab_bar.rs`) and the theme colors (`crates/component/src/theme/theme_color.rs`, `schema.rs`). Port: `runtime/src/glaze/kit/tab/Tab.hx`, `TabBar.hx`, `TabVariant.hx`, `TabAppearance.hx` (new), `runtime/src/glaze/kit/base/Tabs.hx` (`BaseTab.finalStyle`), `runtime/src/glaze/kit/theme/ThemeColor.hx`, `ThemeTokens.hx`, `ThemeConfigColors.hx`.
- **Behaviour of the original.** `Tab::render` writes its height, text size, corner radius, colors and borders after the styles the caller gave, so `.h()`, `.text_size()`, `.bg()`, `.rounded()` on a `Tab` are lost, while `Button` replays the caller's style last. The theme parses `tab.background` but no variant reads it: an inactive tab has no fill, and no hover fill. `TabBar::max_width` caps the whole tab.
- **Addition.**
  - The caller's style is kept apart (`Tab.style()`) and refined last, over the variant's and over the selected and disabled state styles (`BaseTab.finalStyle`). Its `flex_shrink` is left out: a tab never shrinks, as before (the gallery's `flex1()` tabs keep their layout).
  - `Tab.hover((StyleBuilder) -> StyleBuilder)`: a hover style applied after the variant's.
  - Two theme tokens, `tab.hover.background` (`ThemeColor.tabHover`, `ThemeTokens.tabHover`; falls back to `tab.background`) and `tab.hover.foreground` (`tabHoverForeground`; falls back to `tab.active.foreground`, the hover color of the original). They are not in `ThemeColor.FIELD_NAMES`, which stays gpui-kit's list, and `ThemeConfigColors.toJson` writes them only when set.
  - `TabVariant.Custom` (`Tab.custom(?appearance)`, `TabBar.custom(?appearance)`): a rectangular tab with the metrics of `TabVariant.Tab`, filled from the tokens (`tab.background` inactive, `tab.hover.background` and `tab.hover.foreground` under the pointer, `tab.active.background` selected) and shaped by a `TabAppearance`: `topRadius`, `paddings` or `paddingX`, `height`, `textSize`, `bottomBorder(false)` (the bar's bottom line), `sideBorders(false)`, `gap`.
  - `Tab.labelMaxWidth(px)` and `TabBar.labelMaxWidth(px)`: the label alone is truncated with an ellipsis, the prefix, suffix and paddings keep their size. `maxWidth` keeps its meaning (the whole tab).
- **Default.** Unchanged. The stock variants do not read `tab.background` nor the hover tokens (several bundled themes set an opaque `tab.background`, which would cover the bar's bottom line), no bundled theme sets the new keys, and no kit or gallery code sets on a `Tab` a style that the variant used to override.
- **Scope.** None in the golden. A caller that set on a `Tab` a height, text size, background, text color, border, corner radius, gap, overflow, position, display, wrap or alignment that the variant overrode now sees its own value applied.
- **Tests.** `KitTabAdditionsTest` (`tests/unit/src/tests/kit/`): default geometry and fills of a `Tab` bar, the stock variants ignoring opaque tab tokens (same scene), the caller's height, background and corner on every variant, selected or not, `flex_shrink` left to the tab, token fallbacks, theme file keys, `Custom` geometry equal to `Tab`'s, fills from the tokens with hover, every `TabAppearance` setting, a tab's own appearance, `labelMaxWidth` on the bar and on a tab.
- **Upstream.** Not proposed.

### KIT-002: Tab interactions (hover group, hover and drag move listeners, context menu, reveal of the selected tab)

- **Component.** gpui-kit `Tab`, `TabBar`. Port: `runtime/src/glaze/kit/tab/Tab.hx`, `TabBar.hx`.
- **Behaviour of the original.** A `Tab` exposes clicks, mouse buttons, drag, drop and tooltip, but neither its hover nor the moves of a drag. The `context_menu` extension wraps the element in a `ContextMenu`, which `TabBar::child` does not accept. The bar scrolls a clicked tab into view, never a tab selected by code.
- **Addition.**
  - `Tab.group(name)`: the hover group of the tab, for a suffix styled with `groupHover(name, ...)` (a close button shown while the pointer is over the tab).
  - `Tab.onHover((Bool, Window, App) -> Void)`.
  - `Tab.onDragMove(type, (DragMoveEvent<T>, Window, App) -> Void)`: every move of a drag of that type, with the bounds of the tab (which half the pointer is on gives the side of an insertion line).
  - `Tab.contextMenu((PopupMenu, Window, Context<PopupMenu>) -> PopupMenu)`: the tab stays a `Tab` and renders itself inside the `ContextMenu` element, one menu state per tab index.
  - `TabBar.revealSelected(true)`: when the selected index differs from the one of the previous render (and on the first frame), the bar reveals that tab one frame later, with the same motion as a click (a tab added by the same render has its bounds by then).
- **Default.** Unchanged: none of these is set, and `revealSelected` is false, so a selection changed by code still leaves the scroll offset alone (gpui-kit's own tests of that still pass).
- **Scope.** None.
- **Tests.** `KitTabAdditionsTest`: a suffix styled by the hover group, enter and leave reports, the caller's hover style, drag moves reported to every listening tab with its own bounds, a context menu built and activated on a tab of a bar (same tab layout as without), `revealSelected` after a change by code, with a tab added by the same render, on the first frame, yielding to a manual scroll, and off by default.
- **Upstream.** Not proposed.

### KIT-003: Resizable panels (shrink priority, no handle before the first visible panel, handle index, callback during a drag)

- **Component.** gpui-base resizable (`crates/base/src/resizable/mod.rs`, `panel.rs`, `resize_handle.rs`). Port: `runtime/src/glaze/kit/base/resizable/ResizableState.hx` (`adjustByPriority`, `ResizablePanelState.shrinkPriority`, `restoreSize`), `ResizablePanel.hx` (`shrinkPriority`, `leadingHandle`), `ResizablePanelGroup.hx` (`onResizing`), `ResizeHandle.hx` (`ResizeHandleContext.index`).
- **Behaviour of the original.** When the container of a group changes size, the panels that are not `fixed()` share the difference in proportion to their sizes, and a fixed panel never gives anything. A panel with `visible(false)` renders an empty element, but the next panel still carries the handle of the boundary between them: with the first panel hidden, a live handle (hairline, resize cursor, drag) stays on the leading edge of the group, and dragging it resizes the stored size of the hidden panel. A handle appearance is told the axis, the edge and the state of its handle, not which divider of the group it draws. `on_resize` is called once, when a drag ends.
- **Addition.**
  - `ResizablePanel.shrinkPriority(priority:Int)`: when the container shrinks, the panels of the highest priority give up space first, each down to the start of its size range, then the next priority; panels of one priority share in proportion to their sizes. A fixed panel with a priority takes part at its rank; when the container grows again it gets back what it gave (the panel that shrank last first), then the panels that are not fixed share the rest as before. A resize by the user (a drag, `resizePanel`) makes the sizes of that moment the ones to keep. A fixed panel without a priority never shrinks.
  - A panel carries its leading handle only when a visible panel comes before it in the group.
  - `ResizeHandleContext.index():Null<Int>`: `0` for the divider between the first two panels, `null` for a standalone handle.
  - `ResizablePanelGroup.onResizing((Entity<ResizableState>, Window, App) -> Void)`: called on every move of a handle drag, after the sizes changed. `onResize` is unchanged.
- **Default.** Unchanged for a group whose leading panels are all visible: without any priority in a group, `adjustToContainerSize` runs gpui-kit's code.
- **Scope.** The handle of a hidden first panel is a fix of a defect of the original, made without a reference patch: a group whose first panel is hidden (the gallery's Resizable page after "Toggle Left", which no golden scene shows) no longer draws the hairline on its leading edge. Not fixed: a hidden panel between two visible ones still leaves its handle to the next panel.
- **Tests.** `KitResizableAdditionsTest`: a tree, an editor and a player shrinking in priority order down to their minimums and growing back, a user resize kept when the container grows back, the same group without priorities following gpui-kit's rule, the indices given to an appearance, no handle and no drag on the leading edge with the first panel hidden (and the handle back when it shows), `onResizing` on every move and `onResize` once.
- **Upstream.** The hidden panel handle is worth reporting to gpui-kit; not reported yet.

### KIT-004: Tree (explicit folders, selection kept by id, click without toggle, navigation keys, drag and drop of rows)

- **Component.** gpui-base `tree.rs` (`TreeItem`, `TreeState`, `Tree`) and gpui-kit `crates/component/src/tree.rs`. Port: `runtime/src/glaze/kit/base/Tree.hx`, `runtime/src/glaze/kit/tree/Tree.hx`.
- **Behaviour of the original.** An item is a folder when it has children, so an empty folder is a leaf. `set_items` drops the selection. A click on a folder always toggles it. The tree binds the four arrows only, and the left arrow does nothing on a leaf. Rows can be dragged only with the base `Tree` and rows made by hand.
- **Addition.**
  - `TreeItem.folder(folder:Bool)`: an explicit answer to `isFolder()`, kept by `clone()`. An empty folder expands, collapses and emits `TreeEvent` like any other.
  - `TreeState.setItems(items, cx, keepSelection:Bool = false)`: with `true`, the selected and right clicked entries are found again by their ids in the new list (dropped when gone or no longer visible).
  - `Tree.toggleOnClick(false)` (base and kit): a click selects without toggling; a double click, Enter, the left and right arrows and `TreeState.toggleExpanded(ix, cx)` toggle.
  - `Tree.navigationKeys(true)` (base and kit): Home, End, PageUp, PageDown (a page is what fits in the tree, less one entry) move the selection and scroll it into view; the left arrow on a leaf or a collapsed folder selects its parent (`TreeState.parentIndex(ix)`). The four keys are read by a key listener on the tree, no key binding is added.
  - Kit `Tree` drag and drop, on Glaze's `onDrag`, `dragOver`, `canDrop` and `onDrop`: `dragEntries(value, preview)` (a row whose value is not null is a drag source), `dropOnEntries(type, onDrop, ?canDrop)` with `dropTargetStyle(style)` (the theme's `drop_target` background by default), `dropOnRoot(type, onDrop, ?canDrop)` with `rootDropTargetStyle(style)` for a drop outside every accepting row.
- **Default.** Unchanged: without `folder`, `keepSelection`, the two options and the drag and drop calls, the code paths are gpui-kit's. A row gets an element id only when drag and drop is set.
- **Scope.** None.
- **Tests.** `KitTreeAdditionsTest`: `isFolder` by children or by `folder`, an empty folder toggling with its events, the selection following its item across `setItems` and dropped without the argument, a click that only selects with `toggleOnClick(false)` (double click, key and state toggle), the default click toggling, Home, End, PageUp and PageDown with the page size and the scroll, left to the parent, the keys doing nothing by default, a row dropped on a folder with its highlight, a refusing row, a drop on the root with its own rule, a row without a value.
- **Upstream.** Not proposed.

### KIT-005: TitleBar (platform per instance, window control buttons that handle their clicks on the Windows look)

- **Component.** gpui-kit `TitleBar` (`crates/component/src/title_bar.rs`). Port: `runtime/src/glaze/kit/TitleBar.hx`, `runtime/src/glaze/kit/TitleBarPlatform.hx` (new).
- **Behaviour of the original.** The platform paths are chosen at compile time (`cfg!(target_os)`); the port reads the globals `OperatingSystem.current` (which also decides the key bindings of the whole app) and `TitleBar.isWeb`. On Windows the minimize, maximize and close buttons are window control areas only: the system acts on a click inside them. Ceramic hands the drag areas to the native window, not the button areas, so those buttons do nothing in the port. `on_close_window` is kept on Linux only.
- **Addition.**
  - `TitleBar.platform(platform:Null<TitleBarPlatform>)` with `TitleBarPlatform.Mac`, `Windows`, `Linux`, `Web`: the look and behaviour of one title bar (left padding, window controls, drag area, double click, window menu), whatever the globals say. `null`, the default, follows them.
  - On the Windows look the three buttons handle their clicks like those of the Linux look: `Window.minimizeWindow()`, `zoomWindow()` (maximize or restore), and the close handler or `removeWindow()`. They stay window control areas. `TitleBar.controlClicks(false)` gives back buttons that are control areas only.
  - `onCloseWindow` is kept whatever the platform at the time of the call, and used by the looks whose buttons handle their clicks (Linux, and Windows with `controlClicks`).
- **Default.** The rendering is unchanged on every platform. Behaviour changes on Windows only: the three buttons, which did nothing, now act on the window.
- **Scope.** None in the golden (it renders the macOS path).
- **Tests.** `KitTitleBarAdditionsTest`: one instance taking each platform under another operating system (control areas, left padding) without moving the global, the scene of a given platform equal to the scene of that operating system, the buttons of the Windows look minimizing, maximizing, restoring and closing (given or global platform), no window move from a press on a button, the close handler, `controlClicks(false)`.
- **Upstream.** Not applicable (gpui-kit's Windows platform handles the control areas).

### KIT-006: Dialog (maximum height, overlay closing on a whole click, public header)

- **Component.** gpui-kit `Dialog` (`crates/component/src/dialog/dialog.rs`) and gpui-base `Dialog` (`crates/base/src/dialog.rs`). Port: `runtime/src/glaze/kit/dialog/Dialog.hx`, `runtime/src/glaze/kit/base/Dialog.hx`.
- **Behaviour of the original.** The surface sets its maximum height (the viewport less a margin on each side) after the caller's style, so `max_h` on a dialog is lost. The backdrop closes the dialog as soon as the left button is pressed on it. `header` is private to the crate.
- **Addition.**
  - `Dialog.maxH(maxHeight:Pixels)` (shadows `Styled.maxH`, like `maxW`) and `Dialog.maxHRatio(ratio:Float)` (a part of the viewport height): the surface is limited to the smallest of these and of the viewport limit.
  - `Dialog.overlayCloseOnClick(true)` (base: `Dialog.closeOnBackdropClick(true)`): the overlay closes the dialog on a click, the left button pressed and released on the overlay itself, instead of on the press. A press inside the dialog released on the overlay (the end of a text selection) leaves it open. `overlayClosable(false)` still disables the dismissal.
  - `Dialog.header(header)` is public.
- **Default.** Unchanged: no height limit of its own, close on the press, no header.
- **Scope.** None.
- **Tests.** `KitDialogAdditionsTest`: the default height limit, `maxH`, `maxHRatio`, both, values above the viewport limit, a short dialog left alone, the default close on a press, the four press and release combinations and another button with `overlayCloseOnClick`, `overlayClosable(false)` over it, a header laid out above the title inside the paddings.
- **Upstream.** Not proposed.

### KIT-007: the application menus as a popup menu

- **Component.** gpui-kit `PopupMenu` (`crates/component/src/menu/popup_menu.rs`, `with_menu_items`, `pub(crate)`) and `DropdownMenu` (`dropdown_menu.rs`). Port: `runtime/src/glaze/kit/menu/PopupMenu.hx`, `DropdownMenu.hx`.
- **Behaviour of the original.** `with_menu_items`, which fills a popup menu from the items of an application menu (`OwnedMenuItem`), is reserved to the crate: only `AppMenuBar` uses it, one popup per menu of the bar.
- **Addition.**
  - `PopupMenu.withMenuItems(items, window, cx)` is public.
  - `PopupMenu.withAppMenus(window, cx, ?skip:Array<String>)`: every menu set with `cx.setMenus` becomes a submenu named like it (`skip` leaves menus out by name). Actions keep their checked and disabled states and are dispatched like those of the menu bar; system menus (Services) have no drawn equivalent and are left out, as in `AppMenuBar`.
  - `DropdownMenu.appMenu(button, ?anchor, ?skip)` (static extension of `Button`): that menu behind a button, anchored to it.
- **Default.** Unchanged: nothing calls these.
- **Scope.** None.
- **Tests.** `KitMenuAdditionsTest`: the menus as submenus with separators, disabled and checked items and nested submenus, `skip`, the items of one menu through `withMenuItems`, no menus, and a button opening the app menu whose items, at two depths, dispatch their actions to the handlers around the button.
- **Upstream.** Not proposed.

### KIT-008: SuggestInput, a text field with a filtered list of suggestions

- **Component.** New: `runtime/src/glaze/kit/input/SuggestInput.hx` (`SuggestInput`, `SuggestInputState`, `SuggestInputEvent`). gpui-kit has no such component: its `Combobox` and `Select` only take a value from their list. The gallery's `InputCompletion` story (`crates/story/src/stories/input_completion.rs`) shows the pattern, a menu owned by the application around an `Input`; the component packages it for the case of an HTML `<input list>` with a `<datalist>`.
- **Addition.** `SuggestInputState` (an entity, like `InputState`, which it holds as `input`) carries the suggestions, the filter and the open list; `SuggestInput.component(state)` draws the `Input` and, under it, the list in a deferred layer. Typing opens the list of the suggestions that contain the text, whatever the case, those that start with it first (`withFilter` replaces the rule). The down arrow opens it too (everything on an empty field). Up and down move the highlighted row; none is highlighted until the first down, so Enter keeps the text as typed (`Submit`). Enter on a highlighted row or a click on a row replaces the text (`Change`, then `Accept`). Escape closes the list and is left to the surroundings when the list is closed. The list closes when the field loses the focus. The keys are taken with `captureAction` on the field's wrapper, before the input sees them, only while they mean something to the list.
- **Default.** Not applicable: a new component, nothing else uses it.
- **Scope.** None.
- **Tests.** `KitSuggestInputTest`: filtering and its order while typing, case, Enter keeping free text, arrows and Enter picking, the ends of the list and up leaving it, down on an empty field, Escape closing then propagating, a click picking, the list placed under the field and scrolled to the highlight, `setValue` and `setSuggestions`, the blur closing the list.
- **Upstream.** Not proposed.

### KIT-009: TitleBar (no window buttons, button width, fullscreen padding)

- **Component.** gpui-kit `TitleBar` (`crates/component/src/title_bar.rs`). Port: `runtime/src/glaze/kit/TitleBar.hx`.
- **Behaviour of the original.** The Windows and Linux looks always draw their minimize, maximize and close buttons, 34 px wide (`TITLE_BAR_HEIGHT`). In a fullscreen window the inner bar gets 12 px of left padding on every native look, whatever the caller's own padding.
- **Addition.**
  - `TitleBar.windowControls(false)`: the bar draws no window button and keeps everything else of its look (padding, drag area, double click). For a window that keeps the decorations of the system.
  - `TitleBar.controlWidth(px)`: the width of each window button.
  - The 12 px of a fullscreen window are added only when the caller did not set a left padding on the bar (`pl`, `px`, `p`): a caller's padding is then the whole left padding.
- **Default.** `windowControls` is true and `controlWidth` is null (34 px): unchanged. The fullscreen rule changes one case: a bar with a left padding set by the caller, in a fullscreen window, loses the extra 12 px.
- **Scope.** None in the golden (no scene is fullscreen, none sets a left padding on a title bar).
- **Tests.** `KitTitleBarAdditionsTest`: no control area and no click on the buttons' place with `windowControls(false)`, the scene of `windowControls(true)` equal to the default, the place of the buttons and their clicks with `controlWidth(46)`, the left of the title in fullscreen with the default padding (92), a padding of 20 and a padding of 0.
- **Upstream.** Not proposed.

### KIT-010: Button custom variant (hover and active foreground, exact colors)

- **Component.** gpui-kit `ButtonCustomVariant` (`crates/component/src/button/button.rs`). Port: `runtime/src/glaze/kit/button/Button.hx`.
- **Behaviour of the original.** A custom variant has one foreground for every state. Its resting background is not the color given: it is that color mixed with 20 % of transparent in Oklab (`color.mix_oklab(transparent, 0.2)`), and the border of an outline button is mixed with 40 % of transparent white. Hover and active backgrounds are used as given.
- **Addition.** `ButtonCustomVariant.hoverForeground(color)` (the hovered button, and the pressed one unless `activeForeground(color)` is set), `activeForeground(color)`, and `exact()`: the resting background and the outline border are the color given, unmixed. The disabled state is unchanged (15 % of the color).
- **Default.** The three are unset: the styles of the four states are the original's. `ButtonVariantTools.equals` compares the new fields.
- **Scope.** None.
- **Tests.** `KitButtonAdditionsTest`: one foreground in every state by default, the hover foreground on the hovered and the pressed button (filled and outline), an active foreground over it, the diluted resting background and border by default and the given color with `exact()`, equality, the scene of a button with the fields left unset equal to the scene without them.
- **Upstream.** Not proposed.

### KIT-011: TabBar, a last empty space set by the caller is always drawn

- **Component.** gpui-kit `TabBar` (`crates/component/src/tab/tab_bar.rs`). Port: `runtime/src/glaze/kit/tab/TabBar.hx`, `runtime/src/glaze/kit/dock/TabGroupSkin.hx`.
- **Behaviour of the original.** `last_empty_space` (12 px by default) is drawn after the last tab only when the bar has a suffix or the menu button.
- **Addition.** An element given with `TabBar.lastEmptySpace(element)` is drawn after the last tab in every case, so it can hold a button that follows the last tab. The default one keeps the original's rule, and so do the dock's tab groups (they set theirs through an internal setter that keeps the rule).
- **Default.** Unchanged for a bar that does not call `lastEmptySpace`. A bar that called it without a suffix or a menu, where it was ignored, now draws it.
- **Scope.** None in the golden (only the dock sets it, with the original's rule).
- **Tests.** `KitTabAdditionsTest.testALastEmptySpaceSetByTheCallerIsAlwaysDrawn`.
- **Upstream.** Not proposed.

### KIT-012: Tab, a style for the label alone

- **Component.** gpui-kit `Tab` (`crates/component/src/tab/tab.rs`). Port: `runtime/src/glaze/kit/tab/Tab.hx`.
- **Behaviour of the original.** A style set on a tab applies to the whole tab: its prefix, suffix and children take the text color and the decorations too.
- **Addition.** `Tab.labelStyle((StyleBuilder) -> StyleBuilder)` styles the label alone (a color, a strikethrough). Without a label box (no `maxWidth`, no `labelMaxWidth`) the label is wrapped in a box that takes the style.
- **Default.** Null: the label is added as before, without a box.
- **Scope.** None.
- **Tests.** `KitTabAdditionsTest.testLabelStyleStylesTheLabelAlone`: same geometry, one styled box inside the tab that leaves the suffix out, and the style on the capped box with `labelMaxWidth`.
- **Upstream.** Not proposed.

### KIT-013: Resizable, the thickness of the handle line

- **Component.** gpui-base `ResizeHandle` and `ResizablePanelGroup` (`crates/base/src/resizable`). Port: `runtime/src/glaze/kit/base/resizable/ResizeHandle.hx`, `ResizablePanel.hx`, `ResizablePanelGroup.hx`, `runtime/src/glaze/kit/resizable/Resizable.hx`.
- **Behaviour of the original.** The hairline of a handle is 1 px (`HANDLE_SIZE`), drawn over the first pixel of the panel after the boundary, inside a band of 4 px on each side.
- **Addition.** `ResizablePanelGroup.handleSize(px)` and `ResizeHandle.handleSize(px)` set the thickness; an appearance reads it with `ResizeHandleContext.size()`, and the kit's appearance draws its line with it. Zero is allowed: nothing is drawn at rest over the panels, and the band (4 px on each side of the boundary) still resizes and still shows the kit's hover indicator.
- **Default.** Null: 1 px, the same elements with the same sizes.
- **Scope.** None.
- **Tests.** `KitResizableAdditionsTest`: the line of 1 px by default and with `handleSize(1)` (same scene), 3 px, none with zero and the panels in place; a drag from each side of a zero handle, nothing outside the band.
- **Upstream.** Not proposed.

### KIT-014: Resizable, sizes changed by a container resize are reported

- **Component.** gpui-base `ResizablePanelGroup`. Port: `runtime/src/glaze/kit/base/resizable/ResizablePanelGroup.hx`.
- **Behaviour of the original.** `on_resize` is called at the end of a handle drag only. When the container changes size the panels are adjusted and nothing is reported.
- **Addition.** `ResizablePanelGroup.onLayoutSizes((Entity<ResizableState>, Window, App) -> Void)` is called after a frame in which the container's size along the axis changed (and once for the first layout), when the panel sizes were adjusted, with the sizes of the state. A separate callback: `onResize` stays the callback of the drags, so existing code is not called more often.
- **Default.** Null: nothing more is called.
- **Scope.** None.
- **Tests.** `KitResizableAdditionsTest.testOnLayoutSizesReportsAContainerResize`: once at the first layout, not on a render without a change, once per container resize with the sizes drawn, not on a drag.
- **Upstream.** Not proposed.

### KIT-015: ListItem and Tree, hover and selected styles of a row

- **Component.** gpui-kit `ListItem` (`crates/component/src/list/list_item.rs`) and `Tree`. Port: `runtime/src/glaze/kit/list/ListItem.hx`, `runtime/src/glaze/kit/tree/Tree.hx`.
- **Behaviour of the original.** A hovered item takes the theme's `list.hover` background and a selected one `list.active` (or the accent): one color for every list of the application.
- **Addition.** `ListItem.hover(style)` and `ListItem.selectedStyle(style)` replace these two for one item; `Tree.rowHover(style)` and `Tree.rowSelected(style)` set them on every row of a tree that has none of its own. The hover style, like the default one, is not applied to a selected or disabled item.
- **Default.** Null: the theme's colors.
- **Scope.** None.
- **Tests.** `KitTreeAdditionsTest`: the same scene at rest, the styles in place of the theme colors under the pointer and on the selected row, an item's own hover over the tree's.
- **Upstream.** Not proposed.

### KIT-016: Tree, the row highlighted by a drag can be another row

- **Component.** Port only (the drag and drop of KIT-004): `runtime/src/glaze/kit/tree/Tree.hx`.
- **Behaviour before.** While an accepted drag is over a row, that row takes the `dropTargetStyle`.
- **Addition.** `Tree.dropTargetFor((ix, entry) -> Null<Int>)` names the row to highlight for the row under the pointer (the parent folder of a file, with `TreeState.parentIndex(ix)`); `null` highlights the tree itself with the `rootDropTargetStyle`. Only the highlight moves: `canDrop` and `onDrop` still get the row under the pointer. The row is followed with drag move listeners and kept in an element state of the tree.
- **Default.** Null: the rows keep their `dragOver` style, nothing else is created.
- **Scope.** None.
- **Tests.** `KitTreeAdditionsTest`: the row under the pointer without it; with it, the folder for one of its files and for itself, the tree for a root file, nothing over a refusing row, the drop given to the row under the pointer, nothing left highlighted.
- **Upstream.** Not applicable.

### KIT-017: Tree, a context menu for the empty area

- **Component.** gpui-kit `Tree` and `ContextMenu` (`crates/component/src/menu/context_menu.rs`). Port: `runtime/src/glaze/kit/tree/Tree.hx`, `runtime/src/glaze/kit/menu/ContextMenu.hx` (`ContextMenuControl`, `withControl`, both internal to the kit).
- **Behaviour of the original.** `context_menu` is for the rows. A menu for the rest of the tree needs a second `context_menu` around it, whose menu stays open when a row then opens its own.
- **Addition.** `Tree.rootContextMenu(builder)` opens a menu on a right click (or a long press) outside the rows. A right click on a row opens the row's menu only (its trigger is inside and stops the event) and closes the tree's if it was open.
- **Default.** Null: the tree element is the same as before.
- **Scope.** None.
- **Tests.** `KitTreeAdditionsTest`: the row's menu on a row, the tree's on the empty area, the tree's replaced by a row's, nothing left open, and the same scene as a tree without it.
- **Upstream.** Not proposed.

### KIT-018: Dialog, a shadow set by the caller is kept

- **Component.** gpui-kit `Dialog` (`crates/component/src/dialog/dialog.rs`). Port: `runtime/src/glaze/kit/dialog/Dialog.hx`.
- **Behaviour of the original.** The dialog sets its own shadow after the caller's style, so `dialog.shadow(...)` has no effect.
- **Addition.** A `shadow` set on the dialog is used instead of the default one, with its opacity following the dialog's entrance like the default (`shadow([])` gives none).
- **Default.** Without a shadow in the caller's style, the default shadow, as before.
- **Scope.** None in the golden (no scene sets a shadow on a dialog).
- **Tests.** `KitDialogAdditionsTest`: the two default shadows, the caller's one in their place with the same dialog geometry, none with an empty list.
- **Upstream.** Not proposed.

### KIT-019: rich text, baseline shift, line height of a span, vertical margins of a box

- **Component.** Port only (ADD-008): `runtime/src/glaze/kit/base/text/InlineHighlight.hx`, `InlineFlow.hx`, `runtime/src/glaze/kit/text/RichText.hx`.
- **Addition.**
  - `InlineHighlight.baselineShiftPx` and `baselineShiftEm` (`RichTextStyle.baselineShift(RichLength)`): the span is drawn that far above the baseline of its line (below when negative), and the line grows to hold it.
  - `InlineHighlight.lineHeightPx` and `lineHeightRelative` (`RichTextStyle.lineHeight(RichLineHeight)`, `Absolute(px)` or `Relative(scale)` of the span's font size): the span takes part in the height of its line with that height, centered on its glyphs. The paragraph's own line height stays the minimum of every line. A `box` with a line height taller than its glyphs is that tall (plus paddings and borders).
  - The top and bottom margins of a `box` (they were ignored) make the line taller; the box keeps its size.
- **Rule kept.** A span without a line height of its own takes part in the line with its glyphs only (the engine's rule for every run): a shifted span grows the line by what leaves the room of the line, not by the whole shift. Give it the paragraph's line height to get the line box of a CSS inline box.
- **Default.** The four fields are null and a box without vertical margins has none: the layout code of a flow without them is the code of before (same operations in the same order). A span with one of the first four is a fragment of its own.
- **Scope.** None: markdown never sets them. A `RichText` box that already had vertical margins (they did nothing) now grows its line.
- **Tests.** `RichTextTest`: a shift up, down and in em, with and without a line height; a small raised span that does not grow the line; a line height larger and smaller than the paragraph's, on one line of two; a box as tall as its line height; the margins of a box above and below; the layout key.

### KIT-020: Alert around an element

- **Component.** gpui-kit `Alert` (`crates/component/src/alert.rs`). Port: `runtime/src/glaze/kit/alert/Alert.hx`.
- **Behaviour of the original.** The body of an alert is its message, a text or a markdown view.
- **Addition.** `Alert.content(element)` shows any element in place of the message (a `RichText`, a few rows), in the same frame, next to the icon and under the title.
- **Default.** Unchanged: without `content`, the message is shown.
- **Scope.** None.
- **Tests.** `KitPopupAdditionsTest`: the message by default, an element drawn at its own size inside the frame, after the icon.
### KIT-021: Style of a separator's label

- **Component.** gpui-kit `Separator` (`crates/component/src/separator.rs`). Port: `runtime/src/glaze/kit/separator/Separator.hx`.
- **Behaviour of the original.** The label has fixed paddings, the extra small text size, the theme's background (which hides the line behind it) and muted foreground. On a surface of another color than the theme's background (a dialog, a card), the label shows as a patch.
- **Addition.** `Separator.labelStyle(s -> ...)` refines the label's style over the kit's own: its background, paddings, text size, weight, letter spacing, color.
- **Default.** Unchanged: without `labelStyle`, the label keeps gpui-kit's look.
- **Scope.** None.
- **Tests.** `KitPopupAdditionsTest`: no quad of the caller's color by default, the label filled with it and without vertical padding with `labelStyle`.
- **Upstream.** Not proposed.

### KIT-022: Tree, rows of different heights

- **Component.** gpui-kit `Tree` (`crates/base/src/tree.rs`, `crates/component/src/tree.rs`). Port: `runtime/src/glaze/kit/base/Tree.hx`, `runtime/src/glaze/kit/tree/Tree.hx`.
- **Behaviour of the original.** The rows are a uniform list: every row has the height of the first one.
- **Addition.** `Tree.rowHeight((ix, entry) -> height)` (Base and component) gives each row its height in pixels. The rows are then a `VirtualList` with these sizes (only the rows in view are built), scrolled through `TreeState.rowScrollHandle()`; `TreeState.scrollbarHandle()` gives the handle of the list in use, and `scrollToItem`, `revealItem`, the selection keys and the page keys (which count rows with their mean height) follow it. The content of a row is laid out in exactly the height given.
- **Default.** Unchanged: without `rowHeight` the tree is the uniform list of gpui-kit, on `scrollHandle()`.
- **Scope.** None.
- **Tests.** `KitTreeAdditionsTest`: rows of 25 and 23.5 px stacked without a gap, click and toggle, the same frame without the hook, a thousand rows of which fewer than sixty are built per frame, End, Home, PageDown and `scrollToItem` on the list in use.
- **Upstream.** Not proposed.

### KIT-023: TitleBar, height, resting color and glyph size of the window buttons

- **Component.** gpui-kit `TitleBar` (`crates/component/src/title_bar.rs`). Port: `runtime/src/glaze/kit/TitleBar.hx`.
- **Behaviour of the original.** A window control button is as high as the bar, its glyph is the small icon size (14 px) in the theme's `foreground`.
- **Addition.** `TitleBar.controlHeight(px)` (a shorter button is centered in the bar), `controlColor(color)` (the glyph at rest; the hover and pressed colors are unchanged) and `controlIconSize(px)`.
- **Default.** Unchanged: the three options are null.
- **Scope.** None.
- **Tests.** `KitTitleBarAdditionsTest`: the default sizes and color, the same frame with the options left null, 46 x 24 buttons centered with 12 px glyphs of the given color, the buttons still act, the theme's color under the pointer.
- **Upstream.** Not proposed.

### KIT-024: Select, a trailing icon keeps its own color

- **Component.** gpui-kit `Select` (`crates/component/src/select.rs`). Port: `runtime/src/glaze/kit/select/SelectState.hx`.
- **Behaviour of the original.** The trailing icon given with `Select.icon` is recolored with the theme's `muted_foreground`, whatever color it was given.
- **Addition.** An icon given with a color of its own (`Icon.textColor`) keeps it.
- **Default.** Unchanged for an icon without a color and for the default caret: muted.
- **Scope.** A `Select` whose icon was given a color that gpui-kit ignores now shows that color. None in the golden (its custom icon has no color).
- **Tests.** `KitStyleHooksTest.testSelectKeepsTheColorOfAGivenIcon`.
- **Upstream.** Not proposed.

### KIT-025: scrollbar thumb inset in the appearance

- **Component.** Port only (DEV-023): `runtime/src/glaze/kit/base/ScrollbarAppearance.hx`, `Scrollbar.hx`.
- **Behaviour of the original.** The thumb stays 4 px from the edge of its 16 px band and from the two ends of the track (`THUMB_INSET`); only a scrollbar's own `ScrollbarStyles` can change it.
- **Addition.** `ScrollbarAppearance.withThumbInset(inset)` (and the `thumbInset` field): the default inset of the thumbs, per scrollbar or globally through `Theme.setScrollbarAppearance`. 0 draws the thumb at the edge of its band, from one end of the track to the other, like a browser's scrollbar.
- **Default.** Unchanged: `thumbInset` is null (4 px) in every preset, the `gpuiKit()` one included. Explicit `ScrollbarStyles` insets still win.
- **Scope.** None.
- **Tests.** `ScrollbarAppearanceTest.testThumbInsetPlacesTheThumbInItsBand`.
- **Upstream.** Not proposed.

### KIT-026: Dialog, the gap between header and body

- **Component.** gpui-kit `Dialog` (`crates/component/src/dialog/dialog.rs`). Port: `runtime/src/glaze/kit/dialog/Dialog.hx`.
- **Behaviour of the original.** The header, the title, the content and the scrolling body are stacked 8 px apart (`gap_y_2`).
- **Addition.** `Dialog.bodyGap(px)` sets that space; 0 puts a scrolling body right under the header, so what scrolls under the header disappears at its bottom edge.
- **Default.** Unchanged: 8 px.
- **Scope.** None.
- **Tests.** `KitDialogAdditionsTest.testBodyGapSetsTheSpaceUnderTheHeader`.
- **Upstream.** Not proposed.

### KIT-027: animated transition of the theme colors

- **Component.** gpui-kit `Theme` (`crates/component/src/theme/mod.rs`, `Theme::change`, the theme update path). Port: `runtime/src/glaze/kit/theme/Theme.hx` (`update`, `setMode`, `colorTransition`, `finishColorTransition`, `isColorTransitionRunning`), `runtime/src/glaze/kit/theme/ThemeColorFade.hx` (new), `runtime/src/glaze/kit/base/motion/Transition.hx` (its timing read by the theme package).
- **Behaviour of the original.** A theme change installs the new colors at once: switching from dark to light flips every color in one frame. Loreline Writer fades its chrome over 300 ms.
- **Addition.** `Theme.update(cx, edit, ?transition)` and `Theme.setMode(mode, ?cx, ?transition)` take a `Transition` (duration, easing); without one, the edited theme's new field `colorTransition` applies, so `change`, `syncSystemAppearance` and the registry's reloads fade too. Each color of `ThemeColor`, each `ThemeTokens` token and `transparent` is mixed in Oklab with premultiplied alpha (`Colorize.mixOklab`, CSS `color-mix(in oklab, ...)`), from the colors on screen to the new ones: solid tokens and linear gradients in the same color space are mixed (stops, positions, angle), a token whose kind changes takes its new value at once. A new theme is installed about 60 times a second (a timer on the background executor, so tests drive it with the test clock), the Base projection is rebuilt and every window is refreshed; the last frame installs the new theme itself, so it ends exactly on its values. Every other field takes its new value at the first frame. An edit during a fade applies to the theme it leads to: if its colors do not change, the fade goes on; else a new fade starts from the colors shown. `globalMut` ends a running fade first, so an edit in place reaches the final theme. Under `cx.reduceMotion()`, with a zero duration, or without a transition, the change is immediate; reduced motion turned on during a fade ends it at the next frame. The syntax colors of `highlightTheme` switch at once.
- **Default.** Unchanged: `colorTransition` is null and no transition is passed, so `update` and `setMode` install the new theme at once, as before.
- **Scope.** None in the golden (no scene sets a transition).
- **Tests.** `ThemeTest`: no change without the option (and with a zero duration), the start (the old colors, the new mode), the middle (Oklab mix of the colors, the tokens and the Base projection, linear and Tailwind's `cubic-bezier(0.4, 0, 0.2, 1)`), the end (exactly the new theme), `colorTransition` applied to later changes, an interrupted fade starting from the colors shown, an edit of other fields during a fade, a color edited during a fade, `globalMut` and `finishColorTransition`, reduced motion before and during a fade, a view reading the theme invalidated on each frame, gradient tokens mixed stop by stop.
- **Upstream.** Not proposed.

### KIT-028: travel and duration of a dialog's entrance

- **Component.** gpui-kit `Dialog` (`crates/component/src/dialog/dialog.rs`, the `FadeSlide` and `Fade` entrances, `exit_duration`). Port: `runtime/src/glaze/kit/dialog/Dialog.hx` (`entranceTravel`, `entranceDuration`, `DialogProps`).
- **Behaviour of the original.** `FadeSlide` moves the surface by the theme's short motion distance (`distance_short`, a quarter of a rem) and `FadeSlide` and `Fade` last the theme's normal duration (180 ms): a caller can change them only for every component of the theme.
- **Addition.** `Dialog.entranceTravel(px)`: how far a `FadeSlide` surface starts above its place (still limited by the room above it inside the window). `Dialog.entranceDuration(seconds)`: how long the entrance and the exit of a `FadeSlide` or `Fade` dialog take. The curve stays the theme's `easing_enter`; reduced motion and `None` still show the final state at once; `SlideDown` keeps its own 250 ms.
- **Default.** Unchanged: both are null, so the theme's values apply.
- **Scope.** None in the golden.
- **Tests.** `ComponentModalsTest.testFadeSlideTravelAndDurationCanBeSet`: starts 32 px above its place, moves at 30 ms, rests exactly at its place after the 240 ms set.
- **Upstream.** Not proposed.

### KIT-029: Dialog, the offset of a stacked dialog

- **Component.** gpui-kit `Dialog` (`crates/component/src/dialog/dialog.rs`). Port: `runtime/src/glaze/kit/dialog/Dialog.hx`.
- **Behaviour of the original.** Each dialog is placed 16 px lower per dialog below it (`layer_offset`, `layer_ix * 16`, dialog.rs:668; the port counts only the dialogs below that are still open, DEV-025). An application whose windows are centered over each other cannot place a dialog over another one where it would be alone.
- **Addition.** `Dialog.layerOffset(px)` sets that step for the dialog it is called on; `layerOffset(px(0.))` places it where it would be alone, so a centered dialog over another one is centered like it. The room taken from its maximum height follows the same step. The count of DEV-025 is kept.
- **Default.** Null: 16 px, as before.
- **Scope.** None in the golden (no scene sets it).
- **Tests.** `KitDialogAdditionsTest.testLayerOffsetSetsTheStepOfAStackedDialog`: 16 px by default and when given, none with 0, 24 px when given, at the top and centered; a dialog alone does not move.
- **Upstream.** Not proposed.

### KIT-030: TitleBar, a cursor for the window buttons

- **Component.** gpui-kit `TitleBar` (`crates/component/src/title_bar.rs`, `ControlIcon`). Port: `runtime/src/glaze/kit/TitleBar.hx`.
- **Behaviour of the original.** The window control buttons ask for no cursor: the arrow.
- **Addition.** `TitleBar.controlCursor(style)` is the cursor over each of the buttons (minimize, maximize or restore, close).
- **Default.** Null: no cursor asked, as before.
- **Scope.** None.
- **Tests.** `KitTitleBarAdditionsTest.testControlCursorIsTheCursorOverTheButtons`: the arrow and the same frame by default, the pointing hand over the three buttons with the option and the arrow over the rest of the bar, the buttons still act.
- **Upstream.** Not proposed.

### KIT-031: TitleBar, content that can shrink

- **Component.** gpui-kit `TitleBar` (`crates/component/src/title_bar.rs`, the `bar` box). Port: `runtime/src/glaze/kit/TitleBar.hx`.
- **Behaviour of the original.** The box that holds the children is `flex_1` with the automatic minimum width of a flex item: it is never narrower than its content, so content wider than the window pushes the window control buttons out of it, even when a child of the content could shrink (`flex_1().min_w_0()`).
- **Addition.** `TitleBar.shrinkContent(true)` gives that box a minimum width of zero: it takes the room the buttons leave, and a child that can shrink gives way.
- **Default.** False: the box of gpui-kit.
- **Scope.** None.
- **Tests.** `KitTitleBarAdditionsTest.testShrinkContentKeepsTheButtonsInTheWindow`: the buttons pushed out of a 600 px window by a 1000 px row by default; with the option, the buttons at their place and the end of the row against them; the same frame when nothing is too wide.
- **Upstream.** Not proposed.

### KIT-032: Switch, a focus ring of its own

- **Component.** gpui-kit `Switch` (`crates/component/src/switch.rs`). Port: `runtime/src/glaze/kit/switch_/Switch.hx`.
- **Behaviour of the original.** A focused switch takes the theme's focus appearance (`focus_ring`): with `Theme.focusRing` on, the track's border tinted with `ring` and a 3 px halo of `ring` at 50 %; with it off, the tinted border only. An application that turns the theme's ring off for its fields cannot give its switches another one.
- **Addition.** `Switch.ownFocusRing(width, color, ?offset)` draws, around the focused track, a line `width` px wide of `color` (alpha included), `offset` px (0 by default) outside the track's border box, its corners following the track's (CSS `ring-2 ring-color/40`). The track's border keeps its color. It does not depend on `Theme.focusRing`; the switch's own `focusRing(false)` still turns it off.
- **Default.** Null: the theme's focus appearance, as before.
- **Scope.** None.
- **Tests.** `KitSwitchAdditionsTest`: one ring of the color 2 px around the 44 x 24 track, with the theme's ring on and off, the track's border not tinted, an offset of 3 px, none when not focused or with `focusRing(false)`, the track not moved; the theme's appearance without the option.
- **Upstream.** Not proposed.

### KIT-033: TabBar, a reveal of the tab alone

- **Component.** gpui-kit `TabBar` (`crates/component/src/tab/tab_bar.rs`) and the reveal of KIT-002. Port: `runtime/src/glaze/kit/tab/TabBar.hx` (`TabRevealMode`, `TabReveal`).
- **Behaviour of the original.** A clicked tab (and with `revealSelected` a tab selected by code) is scrolled into view with part of each neighbour; for the last tab, the strip goes to its end, `lastEmptySpace` included.
- **Addition.** `TabBar.revealMode(TabRevealMode.Nearest)`: the strip scrolls only when the tab itself is cut, by the least distance that shows it whole; the neighbours and what follows the last tab are left where they are. The spring of the reveal is the same.
- **Default.** `Peek`: the reveal of before.
- **Scope.** None.
- **Tests.** `KitTabAdditionsTest`: `Peek` by default (the end of the strip for the last tab, the same offset when given); with `Nearest`, the last tab against the end of the view without the empty space after it, no move for a tab in view, the first tab against the start, a clicked cut tab shown whole.
- **Upstream.** Not proposed.

### KIT-034: Slider, a size

- **Component.** gpui-kit `Slider` (`crates/component/src/slider.rs`). Port: `runtime/src/glaze/kit/slider/Slider.hx`.
- **Behaviour of the original.** One size: a 16 px thumb on a 6 px bar, in a 24 px track. Too large for a dense row of 24 px next to small fields.
- **Addition.** `Slider` is `Sizable`: `withSize(Small)` (and `XSmall`) gives a 10 px thumb on a 4 px bar, in a 16 px track. Values, events and interactions are unchanged.
- **Default.** `Medium`: the slider of before.
- **Scope.** None.
- **Tests.** `KitValueControlsAdditionsTest`: a slider is 24 px high, a small one 16 px, of the same width.
- **Upstream.** Not proposed.

### KIT-035: NumberInput, without its buttons, and a prefix to drag

- **Component.** gpui-kit `NumberInput` (`crates/component/src/input/number_input.rs`, `crates/base/src/number_input.rs`). Port: `runtime/src/glaze/kit/input/NumberInput.hx`, `runtime/src/glaze/kit/base/NumberInput.hx`.
- **Behaviour of the original.** The value is always between a decrement and an increment button, and centered. The prefix is a plain adornment.
- **Addition.** `stepButtons(false)` leaves the buttons out: the text is aligned to the left like a plain input, and the `up` and `down` keys still step the value. `onScrub(handler)` makes the prefix a handle to drag sideways, with a left-right resize cursor: the handler is told `NumberScrub.Started` once, `Moved(distance)` at each move with the horizontal distance in pixels from where the drag started, then `Ended` when the pointer is released. Changing the value is left to the caller, as it is for steps.
- **Default.** Buttons shown, no handle: the number input of before.
- **Scope.** None.
- **Tests.** `KitInputAdditionsTest`: without its buttons the field draws two icons less and keeps its size, a prefix without `onScrub` starts no drag, a drag of the prefix tells `Started` once, the distance to the right and back, then `Ended` once.
- **Upstream.** Not proposed.

### KIT-036: NumberInput, expressions

- **Component.** The same as KIT-035, and `runtime/src/glaze/kit/input/NumberExpression.hx` (new).
- **Behaviour of the original.** A number input installs the number mask on its state: only a number can be typed.
- **Addition.** `expressions(true)` does not install the mask, so that `136+8` can be typed. `NumberExpression.evaluate(text)` computes such a text (numbers, `+`, `-`, `*`, `/`, parentheses, the usual priorities) and gives null for what is not an expression. The caller computes the text when it validates it.
- **Default.** False: the mask of before.
- **Scope.** None.
- **Tests.** `NumberExpressionTest`: numbers, operations and priorities, what is not an expression.
- **Upstream.** Not proposed.

### KIT-037: AngleDial, a new component

- **Component.** None in gpui-kit. Port: `runtime/src/glaze/kit/dial/AngleDial.hx` (new).
- **Behaviour of the original.** The kit has no control for an angle.
- **Addition.** `AngleDial.component(id)`: a ring with a needle. `value` in degrees (0 to the right, growing clockwise), `step`, `onChange` at each move, `onRelease` when the pointer is released, `color`, `withSize`, `disabled`. A press points the needle at the pointer by the shortest way; a drag turns it, and counts past a full turn in both directions.
- **Default.** Not applicable.
- **Scope.** None.
- **Tests.** `KitValueControlsAdditionsTest`: its size, a press under the center gives 90, the shortest way from 350 gives 360, a drag from the right to the left by the bottom gives 180 through multiples of the step, a disabled dial tells nothing.
- **Upstream.** Not proposed.

### KIT-038: CurveEditor, a new component

- **Component.** None in gpui-kit. Port: `runtime/src/glaze/kit/curve/CurveEditor.hx` (new).
- **Behaviour of the original.** The kit has no editor of a timing curve.
- **Addition.** `CurveEditor.component(id)`: draws a timing curve from (0, 0) to (1, 1) with the points of its pace under it. `bezier` (`[x1, y1, x2, y2]`, as CSS `cubic-bezier()`) shows two handles to drag: `onChange` at each move, `onRelease` when the handle is released; x stays between 0 and 1, y may go past by `overshoot`. `curve` draws any function of time instead, `faded` dims the handles, `color` and `frame` set the colors, `pace(false)` hides the points. The drawing follows the size of the element. `CurveEditor.valueAt(bezier, time)` gives the value of a bezier curve.
- **Default.** Not applicable.
- **Scope.** None.
- **Tests.** `KitValueControlsAdditionsTest`: the value of a bezier curve (the line, an ease, an overshoot), the size, a handle dragged to the middle of the square, a handle stopped at 0 in time and at 1.34 in value, no handle without numbers.
- **Upstream.** Not proposed.

### KIT-039: Dock, an accent on the active tab

- **Component.** gpui-kit dock skin (`crates/component/src/dock/tab_panel.rs`). Port: `runtime/src/glaze/kit/dock/DockSkin.hx`, `SkinShared.hx`, `TabGroupSkin.hx`.
- **Behaviour of the original.** The active tab of a group is told by its background and text colors, from the theme.
- **Addition.** `Tab.topAccent(color, ?width)` draws a line of `color`, 2 px thick by default, along the top of a selected tab, over its whole width (prefix, label and suffix). `DockSkin.setActiveTabAccent(color, cx, ?width)` gives it to the active tab of every group and to the title of a panel shown without tabs: an accent of the application, or with 1 px and the border color the edge of the active surfaces over a strip that has none.
- **Default.** Null: no line, as before.
- **Scope.** None.
- **Tests.** `KitTabAdditionsTest`: only the selected tab draws the line, from one border to the other, 2 px or the given width, and the tab keeps its size. `KitDockAdditionsTest`: one line on the active tab of a dock, its width, and none once the accent is taken away.
- **Upstream.** Not proposed.

### KIT-040: Tooltip, an arrow, colors and a gap

- **Component.** gpui-kit `Tooltip` (`crates/component/src/tooltip.rs`). Port: `runtime/src/glaze/kit/tooltip/Tooltip.hx`, `runtime/src/glaze/kit/base/Tooltip.hx`, `runtime/src/glaze/kit/theme/Theme.hx`.
- **Behaviour of the original.** A tooltip is a popup of the colors of popovers, 0.75 rem from what it describes, without an arrow.
- **Addition.** Theme settings: `tooltipArrow` draws a triangle aimed at what the tooltip describes, on the side the positioner chose (after a flip); `tooltipBackground`, `tooltipForeground`, `tooltipBorder` give tooltips colors of their own; `tooltipGap` sets the distance in pixels.
- **Default.** No arrow, null colors and gap: the tooltip of before.
- **Scope.** None.
- **Tests.** `KitTooltipAdditionsTest`: the popup has the given color, 4 px then 14 px from its area with these gaps, and a path is drawn with the arrow only, around a popup of the same size.
- **Upstream.** Not proposed.

### KIT-041: Tooltip, shown for a gesture

- **Component.** The same as KIT-040.
- **Behaviour of the original.** A tooltip shows when the pointer rests on its element.
- **Addition.** `Tooltip.showAt(area, text, window, cx, ?placement)` shows a tooltip for an area of the window at once, without a hover, for a gesture that tells its value while it lasts; `Tooltip.hideShown(window, cx)` hides it.
- **Default.** Not applicable.
- **Scope.** None.
- **Tests.** `KitTooltipAdditionsTest`: a tooltip shown for an area without a hover, to the right of the area and at its height, then hidden.
- **Upstream.** Not proposed.

### KIT-042: Popover, any element as its trigger

- **Component.** gpui-kit `Popover` (`crates/component/src/popover.rs`). Port: `runtime/src/glaze/kit/popover/Popover.hx`.
- **Behaviour of the original.** The trigger of a popover is a `Selectable` element (a button).
- **Addition.** `Popover.triggerElement(build)` takes any element as the trigger (a mark in a drawing, a row of a list); `build` is given whether the popover is open.
- **Default.** Not applicable.
- **Scope.** None.
- **Tests.** `KitPopupAdditionsTest`: a plain element opens its popover on a click and closes it on another, and is told whether it is open.
- **Upstream.** Not proposed.

### KIT-043: icons added

- **Component.** The icons of `resources/icons` (`IconName`).
- **Behaviour of the original.** The 106 icons of gpui-kit, and 5 for the find widget.
- **Addition.** 14 Lucide icons for the tools of an editor: `bounding-box`, `code`, `diamond`, `grid-3x3`, `hand`, `image`, `link`, `lock`, `magnet`, `move`, `repeat`, `scaling`, `square-dashed`, `type`.
- **Default.** Not applicable.
- **Scope.** None.
- **Tests.** `ComponentFoundationsTest` counts the icons.
- **Upstream.** Not proposed.

### KIT-044: Switch, a thumb color for each state, and a custom size

- **Component.** gpui-kit `Switch` (`crates/component/src/switch.rs`). Port: `runtime/src/glaze/kit/switch_/Switch.hx`.
- **Behaviour of the original.** The thumb has one color for both states (`switch.thumb.background`), and a size other than the named ones draws the medium switch.
- **Addition.** `Switch.thumbColor(off, ?on)` gives the thumb a color while the switch is off, and optionally another while it is on. `withSize(Size(height))` draws a track `height` px high and `2 * height - 2` px wide, with a thumb of `height - 4` px.
- **Default.** The thumb color of the theme, the named sizes as before.
- **Scope.** A switch given a custom size was drawn medium before; none in the kit or its gallery.
- **Tests.** `KitSwitchAdditionsTest`: a size of 14 draws a 26 x 14 track and a 10 px thumb two pixels inside, the named sizes are as before, the thumb takes the color of its state.
- **Upstream.** Not proposed.

### KIT-045: ColorSelect, a field without its caret or its border

- **Component.** gpui-kit `ColorSelect` (`crates/component/src/color_picker.rs`). Port: `runtime/src/glaze/kit/colorpicker/ColorPicker.hx`.
- **Behaviour of the original.** The field is framed like a `Select`: a border, a swatch whose size follows the size of the field, the hexadecimal value, a caret.
- **Addition.** `caret(false)` leaves the caret out, `bordered(false)` gives the border the color of the field until it is focused or open, `swatchSize(pixels)` sets the size of the swatch.
- **Default.** Caret and border shown, the swatch of the size: the field of before.
- **Scope.** None.
- **Tests.** `KitInputAdditionsTest`: without its caret the field draws one icon less, a swatch of 14 px is 2 px smaller than the default one, without its border the field keeps its size and its quads.
- **Upstream.** Not proposed.

### KIT-046: Tree, several rows selected

- **Component.** gpui-kit `Tree` (`crates/base/src/tree.rs`, `crates/component/src/tree.rs`). Port: `runtime/src/glaze/kit/base/Tree.hx`, `runtime/src/glaze/kit/tree/Tree.hx`.
- **Behaviour of the original.** One selected row at most. A click selects the row whatever modifier is held.
- **Addition.** `Tree.multiSelect(true)`: a click with the platform key or Control adds a row to the selection or takes it out, a click with Shift selects from the row the selection is at to the clicked one (disabled rows left out), a plain click or a navigation key selects one row. The state emits `TreeEvent.SelectionChanged(ids)` when a click or a key changes the selection. `TreeState.selectedIndices()`, `selectedIds()` and `setSelectedIds(ids, cx)` read and give the selection (given, it emits nothing). The selection follows its items when a folder is expanded or collapsed, and across `setItems(..., keepSelection)`.
- **Default.** False: one row, no event, as before.
- **Scope.** `TreeEvent` has one more case: a `switch` on it that lists every case has to take it.
- **Tests.** `KitTreeAdditionsTest`: without the option a modifier click selects one row; with it, adding, removing, extending in both directions, the plain click, the events; a given selection, kept across an expansion and a new list of items.
- **Upstream.** Not proposed.

### KIT-047: Dock, the close button of a tab on hover

- **Component.** The same as KIT-039.
- **Behaviour of the original.** With close buttons shown, every closable tab shows its button all the time.
- **Addition.** `DockSkin.setCloseButtonOnHover(true, cx)`: the button of a tab that is not the active one is hidden until the pointer is over the tab. Its room is kept, so the tabs do not move. The active tab always shows its button.
- **Default.** Off: every button shown, as before.
- **Scope.** None.
- **Tests.** `KitDockAdditionsTest`: the buttons keep their place, only the active tab draws its cross, the pointer over an inactive tab brings its cross back and leaving hides it.
- **Upstream.** Not proposed.

### KIT-048: Tree, a drop before, inside or after a row

- **Component.** `glaze.kit.tree.Tree`.
- **Behaviour of the original.** No drag and drop of the rows. With KIT-004, a row takes a drop on itself, and the tree takes a drop outside every row.
- **Addition.** `dropAroundEntries(type, onDrop, ?canDrop)`: the top quarter of a row drops before it, the bottom quarter after it, the rest inside it, and `onDrop` gets the place (`TreeDropPlace`: `Before`, `Inside`, `After`). A place `canDrop` refuses is not offered and the nearest accepted one is taken, so a row that takes nothing inside is split in two halves. While the drag is over a row, a line shows at the top or at the bottom of the row (`insertionLineStyle`, 2 pixels of the theme's `drag_border` by default, starting at `insertionInset`), or the row takes the `dropTargetStyle` for a drop inside. The line is drawn over the row: nothing moves. `Tree.dropPlaceAt` gives the place of a height in a row.
- **Default.** Off: without the call, rows drop as before.
- **Scope.** Use `dropAroundEntries` or `dropOnEntries` for a type of drag, not both. `dropTargetFor` (KIT-016) applies to `dropOnEntries` only.
- **Tests.** `KitTreeAdditionsTest`: `testDropPlaceAtSplitsARow`, `testARowIsDroppedBeforeInsideAndAfterAnother`, `testARowThatTakesNothingInsideIsSplitInTwo`, `testARowDoesNotDropAroundItselfAndTheLineLeavesWithThePointer`, `testTheInsertionLineStartsAtItsInset`.
- **Upstream.** Not proposed.

### KIT-050: Dock, which panel may go where

- **Component.** `glaze.kit.base.dock.DockArea`, `glaze.kit.base.dock.TabGroup`.
- **Behaviour of the original.** Any panel can be dragged to any region, the centre and the three docks alike.
- **Addition.** `DockArea.setDropPolicy((panel, placement, cx) -> Bool)`: a move the policy refuses does nothing, by a drag or by `movePanel`, and the group a refused panel is dragged over shows no place to land (`TabGroup.acceptsPanel`). `allowsPanel` and `acceptsPanelAt` answer for a region and for a group. `DockArea.placementOf(panel)` gives the region that holds a panel.
- **Default.** No policy: any panel goes anywhere, as before.
- **Scope.** Moves only. `addPanel` and `addPanelView` put a panel where the application says. A tab still takes the hover style of a drag it would refuse.
- **Tests.** `KitDockAdditionsTest.testAPolicyKeepsAPanelOutOfARegion`.
- **Upstream.** Not proposed.

### KIT-051: Dock, a centre that can be emptied

- **Component.** `glaze.kit.base.dock.DockArea`, `glaze.kit.base.dock.DockAreaRenderer`, `glaze.kit.dock.DockSkin`.
- **Behaviour of the original.** The last panel of the centre can be neither closed nor dragged out, so the centre always shows something.
- **Addition.** `DockArea.setCenterEmptiable(true, window, cx)`: the last panel of the centre closes and drags like any other. `DockAreaRenderer.renderEmptyCenter` fills an empty centre, and `DockSkin.setEmptyCenter((window, cx) -> element, cx)` supplies it.
- **Default.** Off, and an empty centre shows nothing.
- **Scope.** The centre only: a dock that loses its last panel goes away as before. An empty centre takes a panel dragged onto it (KIT-066).
- **Tests.** `KitDockAdditionsTest.testTheLastPanelOfAnEmptiableCentreCloses`.
- **Upstream.** Not proposed.

### KIT-052: Dock, a close that asks first

- **Component.** `glaze.kit.base.dock.DockArea`.
- **Behaviour of the original.** Closing a tab removes its panel at once.
- **Addition.** `DockArea.setCloseHandler((panel, window, cx) -> Bool)` is asked when a tab is closed by the user: false keeps the panel. `DockArea.closePanel(panelId, window, cx)` closes one whatever its group allows, for an application that answered false and decided later (unsaved changes).
- **Default.** No handler: a closed tab closes.
- **Scope.** None.
- **Tests.** `KitDockAdditionsTest.testAClosedTabAsksItsHandlerFirst`.
- **Upstream.** Not proposed.

### KIT-053: Dock, the group of the centre that has the focus

- **Component.** `glaze.kit.dock.DockSkin`, `glaze.kit.dock.TabGroupSkin`, `glaze.kit.tab.Tab`, `glaze.kit.base.dock.DockArea`.
- **Behaviour of the original.** The dock has no notion of a focused group. Every group draws its active tab alike.
- **Addition.** `DockSkin.focusedCenterGroup()` is the group of the centre whose panel last held the keyboard focus (it stays the one while the focus is in a side dock), the first group before any did, and `focusedCenterPanel(cx)` the panel it displays. Both are observable. `setFocusedCenterGroup(node, cx)` sets it without moving the keyboard focus. `setUnfocusedTabForeground(color, cx)` draws the label of the active tab of the other groups in that color, when the centre shows several groups (`Tab.selectedForeground`). `DockArea.groupNodes(placement)`, `activePanelOf(node, cx)` and `groupOf(panel)` are the lookups this needs.
- **Default.** No color: every active tab alike.
- **Scope.** The centre only.
- **Tests.** `KitDockAdditionsTest.testTheCentreKnowsWhichGroupHasTheFocus`.
- **Upstream.** Not proposed.

### KIT-054: Dock, tabs for a lone panel of the centre

- **Component.** `glaze.kit.dock.DockSkin`, `glaze.kit.dock.TabGroupSkin`.
- **Behaviour of the original.** With `PanelStyle.Auto`, a group that holds one panel draws its title, not a tab, wherever it is.
- **Addition.** `DockSkin.setCenterTabsAlways(true, cx)`: the groups of the centre always draw tabs. The groups of the docks keep `PanelStyle.Auto`.
- **Default.** Off.
- **Scope.** None.
- **Tests.** `KitDockAdditionsTest.testALonePanelOfTheCentreKeepsItsTab`.
- **Upstream.** Not proposed.

### KIT-055: Dock, lines between groups that start under the tabs

- **Component.** `glaze.kit.dock.DockSkin`.
- **Behaviour of the original.** The line between two side by side groups, and the one between a side dock and the centre, are drawn over their whole height: they cross the strips of tabs.
- **Addition.** `DockSkin.setDividerTopInset(inset, cx)`: these lines start `inset` pixels under their top, and the line under the strips is carried across the gap, so the strips read as one band.
- **Default.** 0: the whole height.
- **Scope.** Vertical lines only. A group that is not at the top of its column (under a horizontal split) still has the line beside its strip.
- **Tests.** `KitDockAdditionsTest.testTheLineBetweenTwoGroupsStartsUnderTheTabs`.
- **Upstream.** Not proposed.

### KIT-056: Dock, a drop over a panel that takes the pointer

- **Component.** `glaze.kit.base.dock.TabGroup`.
- **Behaviour of the original.** The drop of a dragged panel is listened for on the frame around the panel. A panel whose content takes the pointer itself (a native view) keeps the release from that frame: the place to land is shown, and nothing lands.
- **Addition.** While a drag is over the group, a transparent layer over the panel takes the drop, for a dragged panel and for a host item alike. The frame still listens, and does nothing for a drop the layer took.
- **Default.** Always on: without such a panel, a drop lands as before.
- **Scope.** None.
- **Tests.** The drop tests of `BaseDockTabGroupTest` and `ComponentDockIntegrationTest` now go through the layer.
- **Upstream.** Not proposed.

### KIT-057: Dock, an active tab with the ground of its panel

- **Component.** `glaze.kit.dock.TabGroupSkin`, `glaze.kit.tab.Tab`.
- **Behaviour of the original.** `Panel.titleStyle` colors the title of a panel shown alone. In a strip of tabs, every active tab has the ground of the theme, whatever its panel shows.
- **Addition.** The active tab of a panel that answers `titleStyle` takes its background (`Tab.selectedBackground`): a panel whose content has a ground of its own (a code editor, a view) keeps its tab and its content one surface. The foreground of the style still applies to the lone title only.
- **Default.** A panel that answers no `titleStyle` (the default of `PanelBase`) keeps the ground of the theme.
- **Scope.** The selected tab only.
- **Tests.** `KitDockAdditionsTest.testTheActiveTabTakesTheGroundOfItsPanel`.
- **Upstream.** Not proposed.

### KIT-058: Dock, a lone panel of a dock drawn as a tab

- **Component.** `glaze.kit.dock.DockSkin`, `glaze.kit.dock.TabGroupSkin`, `glaze.kit.tab.Tab`.
- **Behaviour of the original.** With `PanelStyle.TabBar`, a panel alone in its group is a tab with its close button, and the first tab of a bar has no left border: the edge of its container draws that line.
- **Addition.** `DockSkin.setCloseButtonOnLoneTab(false, cx)` hides the close button of a tab alone in its group outside the centre. With `setDividerTopInset` (KIT-055), the first tab of a group keeps its left border (`Tab.firstKeepsLeftBorder`), except in the left dock: the line between two groups starts under the strips, and meets the border of the tab instead of ending under nothing.
- **Default.** Close buttons on lone tabs, and no left border on a first tab, as before.
- **Scope.** None.
- **Tests.** `KitDockAdditionsTest.testALoneTabOfADockGoesWithoutItsCloseButton`.
- **Upstream.** Not proposed.

### KIT-059: Dock, the controls of a tab bar without the line on their left

- **Component.** `glaze.kit.dock.DockSkin`, `glaze.kit.dock.TabGroupSkin`.
- **Behaviour of the original.** The controls at the end of a tab bar (the buttons of the panel, the zoom, the menu) have a border on their left, which sets them apart from the tabs.
- **Addition.** `DockSkin.setToolbarSeparator(false, cx)` leaves that border out. When the tabs do not reach the controls, the line stands alone in the empty part of the bar.
- **Default.** The line is drawn, as before.
- **Scope.** None.
- **Tests.** `KitDockAdditionsTest.testTheControlsOfABarGoWithoutTheLineOnTheirLeft`.
- **Upstream.** Not proposed.

### KIT-060: Text view, the spare width of a table for its last column

- **Component.** `glaze.kit.base.text.TextViewStyle`, `glaze.kit.base.text.NodeRender`.
- **Behaviour of the original.** A table in a frame wider than its content shares the spare width between its columns, in proportion to them. A table of two columns of about the same width is cut in two halves, whatever its first column holds.
- **Addition.** `TextViewStyle.withTableSpareLast(true)` gives all of the spare width to the last column: each column before it is as wide as its content and no wider. This is the layout of a table of names and what they mean (the arguments of a function in the documentation a code editor shows).
- **Default.** The spare width is shared, as before.
- **Scope.** None.
- **Tests.** `TextViewLayoutTest.testTheLastColumnOfATableTakesTheSpareWidth`.
- **Upstream.** Not proposed.

### KIT-061: Dock, a menu on the tabs and the middle button to close them

- **Component.** `glaze.kit.dock.DockSkin`, `glaze.kit.dock.TabGroupSkin`.
- **Behaviour of the original.** A tab has no menu of its own (a panel adds entries to the menu of its bar), and a click of the middle button on it does nothing.
- **Addition.** `DockSkin.setTabMenu(provider, cx)` gives each tab the menu `provider` answers for its panel, opened by a right click (none when it answers null). `DockSkin.setCloseOnMiddleClick(true, cx)` lets the middle button close the panel of a tab, when the panel can be closed.
- **Default.** No menu, and the middle button does nothing, as before.
- **Scope.** None.
- **Tests.** `KitDockAdditionsTest.testAMiddleClickClosesATabAndARightClickOpensItsMenu`.
- **Upstream.** Not proposed.

### KIT-062: Dock, a panel moved to the area of another window

- **Component.** `glaze.kit.base.dock.DockArea`.
- **Behaviour of the original.** An area owns its panels. `DockArea::move_panel` ignores a panel the area does not hold, so a panel cannot go from the area of one window to the area of another: the application has to close it there and build a new one here.
- **Addition.** `DockArea.takePanelFrom(source, sourceWindow, panel, target, window, cx)` moves a panel of `source`, an area drawn in `sourceWindow`, to `target` (an `InsertTarget` of this area, drawn in `window`); `takePanelFromInto(..., placement, size, ...)` moves it into a region, as `addPanel` places a panel. The panel leaves the first area as a closed one does (its group displays its next tab, a group left empty goes away, the focus it held goes to a neighbour) but is not told `onRemoved`: it changes windows, it does not leave the dock. It is told `onAddedTo` with its new group and the new window, what it last heard of `setActive` is carried over (displayed there and displayed here is no new activation), and what it hears next comes with the new window. It keeps the focus if it had it, and is told `setZoomed(false)` if it filled the area it left. The drop policy of the area that takes it is asked (KIT-050, `allowsPanelView`); a refusal, or a target that takes nothing, leaves both areas as they were. Both areas emit `DockEvent.LayoutChanged`. The same `PanelView` shows in the other window: nothing is built again. `DockArea.panelIds()` lists the panels of an area.
- **Default.** Nothing changes for an application that does not call it: `movePanel` still ignores a panel of another area.
- **Scope.** Two areas of the same `App`. Nothing in the dock keeps the window an area or a group was built with for a panel: a panel is handed the window with each call. A panel built by a `PanelRegistry` builder that kept `PanelBuildContext.dockArea()` keeps the area it was built for.
- **Tests.** `KitDockWindowsTest.testAPanelMovesToTheAreaOfAnotherWindow`, `testAPanelThatFilledItsAreaDoesNotFillTheOtherOne`.
- **Upstream.** Not proposed.

### KIT-063: Dock, panels in several OS windows

- **Component.** `glaze.kit.base.dock.DockWindows` (new), `DockWindow`, `DockWindowsOptions`, `DockWindowsState`, `DockWindowsEvent` (new), `glaze.kit.base.dock.DockArea`, `glaze.kit.dock.DockSkin`, `glaze.kit.dock.SkinShared`.
- **Behaviour of the original.** One dock area in one window. A panel cannot be taken out of the window, and `DockAreaState` describes one area.
- **Addition.** `DockWindows` is the family of a main area: the OS windows its panels can go to, each showing a `DockArea` of its own (a centre: tabs and splits, which can lose its last panel). `moveToNewWindow(panel, bounds, cx)` opens a window for a panel, `moveToMainWindow(panel, cx)` brings one back (into the group it left, at the place it had, when the group is still there; else where `DockWindowsOptions.returnTarget` says, or into the region it left), `moveToWindow` and `movePanel` move one between any two areas of the family, `closePanel` closes one wherever it is. A window whose last panel left or was closed closes by itself. When the user closes a window, the close handler of the main area (KIT-052) is asked for each of its panels, with that window; then the panels go back to the main window (`DockWindowClose.MoveToMain`, the default: one refusal keeps the window as it is) or are closed (`ClosePanels`: those the handler let go are closed, the window stays if one is left). A window that goes away without asking gives its panels back to the main area. The windows close with the main window. `dump` writes a `DockWindowsState` (the main area as before, and per window its bounds, its display, its area and the region each panel came from); `load` opens the windows again, a window whose place is on no display any more is brought back onto one (`DockWindows.fitToDisplays`), and where no window can be opened the panels of the windows join the main area (`DockArea.addPanelsFromState`). `DockWindowsState.fromJson` also reads what `DockAreaState.toJson` wrote. The family knows which of its areas was active last (`activeArea`, `activeWindow`, `activePanel`, from the activation of the windows and `DockArea.activePanel`, the panel of the group that has or last had the focus). It emits `DockWindowsEvent` (`LayoutChanged` for any area and for a window opened, closed, moved or resized, `WindowOpened`, `WindowClosed`, `TitleChanged`, `ActiveChanged`, `DragEnded`). The kit draws nothing around the area of a window and chooses nothing of its OS window: `DockWindowsOptions.buildRoot` builds the root view (the title bar the application wants) and `windowOptions` gives the `WindowOptions` (`nativeWindow`: borderless, title bar style and so on). The title of a window follows its active panel (`DockWindowsOptions.title`). `DockSkin.dockWindows(area, window, options, cx)` makes the family of a skinned area: the areas of its windows are built by `DockSkin.linkedArea`, whose skin takes every setting of the main skin, when it is made and each time one changes (`SkinShared.takeSettings`): close buttons, the menu of the tabs, the middle button, the accent and the rest.
- **Default.** An application that makes no family has one area in one window, as before.
- **Scope.** The docks (left, right, bottom) are the main area's only. Moves are by command, and by dragging a tab (KIT-066). Where `App.supportsNativeWindows()` is false, `moveToNewWindow` does nothing.
- **Tests.** `KitDockWindowsTest`: `testAPanelMovesToAWindowOfItsOwnAndBack`, `testTheApplicationSaysWhereAPanelComesBack`, `testAWindowClosesWhenItsLastPanelLeavesOrIsClosed`, `testAPanelGoesFromAWindowToAnother`, `testTheUserClosesAWindowAndItsPanelsComeBack`, `testTheUserClosesAWindowAndItsPanelsCloseWhenTheApplicationSaysSo`, `testTheWindowsCloseWithTheMainWindow`, `testALayoutIsWrittenAndReadWithItsWindows`, `testAWindowWhoseDisplayIsGoneComesBackOnScreen`, `testALayoutWithWindowsIsReadWhereNoWindowCanBeOpened`, with fake platform windows. Real OS windows: the scratch dock sample, on macOS and in Electron.
- **Upstream.** Not proposed.

### KIT-064: Dock, where a drop would land and a drag that lands nowhere

- **Component.** `glaze.kit.base.dock.DockArea`, `TabGroup`, `DragPanel`, `DragEndTracker` (new), `PanelDragEnded` (new), `glaze.kit.base.dock.DockWindows`, `glaze.kit.dock.DragPanelPreview`, `glaze.kit.dock.TabGroupSkin`.
- **Behaviour of the original.** Where a dragged panel lands is resolved by the group the pointer is over, from the drag events it gets. A tab released over nothing that takes panels goes back where it was, and nobody is told.
- **Addition.** `DockArea.insertTargetAt(position, cx)` answers the `InsertTarget` a panel released at a position of the window would get, with the rule a drag over a group follows (`TabGroup.insertTargetAt`: the edges of the content split, its middle and the tab bar add a tab; an area with nothing in its centre answers with its centre). `DockWindows.targetAt(window, position, cx)` and `targetAtDesktop(position, cx)` answer it for any area of a family, with the area and its window, for `DockWindows.movePanel`. A drag of a tab that ends over no tab group makes the area the panel is in emit `PanelDragEnded` (the panel, its group, the position of the pointer in the window of that area), and its family `DockWindowsEvent.DragEnded`. The preview drawn under the pointer carries a `DragEndTracker`, an element that paints nothing and sees the release of the button; a group marks the drag it gets (`DragPanel.markDropped`, also for a drop target of the application's own).
- **Default.** Nothing listens: a tab released over nothing goes back where it was, as before. A group records its bounds when it is drawn.
- **Scope.** The seam a drag from a window to another needs; the drag itself is KIT-066. `targetAtDesktop` only knows where the windows that have an OS window of their own are.
- **Tests.** `KitDockWindowsTest.testADragThatEndsOverNothingIsReported`, `testAPositionResolvesToAPlaceInAnAreaOfTheFamily`.
- **Upstream.** Not proposed.

### KIT-065: Dock, actions that move a panel between windows

- **Component.** `glaze.kit.dock.MoveToNewWindow`, `glaze.kit.dock.MoveToMainWindow` (new), `glaze.kit.dock.TabGroupSkin`.
- **Behaviour of the original.** The dock has two actions, `ToggleZoom` and `ClosePanel`.
- **Addition.** Two more actions of the `dock` namespace, answered by the tab groups of an area that has a family of windows (KIT-063), for the panel the focused group displays: `MoveToNewWindow` (when windows can be opened, the panel can leave its group and is not already alone in its window) and `MoveToMainWindow` (in a window of the family, not in the main area). An application binds them to keys or puts them in a menu; a menu that names a panel which is not the displayed one calls `DockWindows.moveToNewWindow` and `moveToMainWindow` with its id (the menu of a tab, KIT-061, is given the id).
- **Default.** The kit adds no menu entry and no key binding.
- **Scope.** None.
- **Tests.** `KitDockWindowsTest.testTheActionsMoveTheDisplayedPanel`.
- **Upstream.** Not proposed.

### KIT-066: Dock, a tab dragged to another window and out of every window

- **Component.** `glaze.kit.base.dock.DockWindows`, `DockWindowsOptions`, `DockArea`, `TabGroup`, `TabGroupContext`, `DragPanel`.
- **Behaviour of the original.** One area in one window: a tab is dragged within it. In the port, since KIT-063, a panel changes windows by command only, and a group shows a place to land for any dragged panel, also one its area does not hold (the drop then does nothing).
- **Addition.** The tabs of a family (`DockWindows`) are dragged as in VS Code. The drag of a tab may leave its window (`DragPanel` is a `glaze.WindowLeavingDrag`, ADD-021, for any skin: the option is in the dragged value). Over a group of another area of the family, the group shows where the panel would land and the drop moves the panel there (`DockWindows.movePanel`, with the focus), at each kind of place: a tab slot, the middle of the group, a split zone. A tab released over no window of the application, or over one that is not of the family and takes no panel there, gets a window of the family at the pointer (`moveToNewWindow`): placed so that the tab is under the pointer where it was grabbed (`DockWindowsOptions.dragOutTabOrigin` says where the first tab of a new window is drawn in it, for a root that draws a bar above the area), of the default size (or the one `DockWindowsOptions.dragOutSize` gives for that panel), kept whole on the display the pointer is on. A tab that is alone in its window moves its window there. A tab released over a window of the family where nothing takes panels, or over its own group, stays where it was. A drag that is stopped (Escape, ADD-021) clears the places to land. The area the tab left still emits `PanelDragEnded`, and the family `DockWindowsEvent.DragEnded`, when the release is outside every window (no window painted the preview that tells it, KIT-064).
- **How.** A `DragPanel` carries the entity id of the area it comes from (`sourceArea()`): a `NodeId` names a group within one area only, so "dropped back on its own group" compares the area too. An area of a family is told so (`DockArea.setFamily`, internal): its groups ask the drop policy with the view of a panel another area holds, and a drop of such a panel is handed to the family, which moves it once the area is done with the event. A group of an area that is not of the family of the panel shows no place to land and does not take the drop, so the release there counts as over nothing. The family listens to `App.onDragEnded` (ADD-022).
- **Default.** On for a family: `DockWindowsOptions.dragOut` (true) turns it off, `canDragOut` (a predicate per panel) keeps a panel from getting a window of its own. An area without a family is unchanged, except that it no longer shows a place to land for the panel of another area.
- **Scope.** Where the platform does not tell where windows are (Wayland, a browser), tabs stay in their window (ADD-021) and a release outside is reported as before (`DragEnded`); where windows can still be opened (Wayland), a tab released outside of its window gets a window of the family where the system puts it. The docks (left, right, bottom) are the main area's only: a panel dropped in a window lands in its centre.
- **An empty centre.** A centre with nothing in it has no group to take a panel (KIT-051): the documents of an application that all went to other windows could not be dragged back. What fills an empty centre (`renderEmptyCenter`, or the bare centre when the renderer draws nothing there) now takes a dragged panel: one of the area, or of another area of its family, that the drop policy lets into the centre. The whole centre shows the place to land (the drop indicator of the skin, `DockArea.emptyCenterIndicator`), and the panel lands in the centre as `takePanelFromInto` puts it there. A locked area takes nothing, a drag that is stopped clears the indicator (`clearDropIndicators`).
- **Zoom.** Where a tab was grabbed (`DragPanel.dragOffset`) is in the units of its window, and `dragOutTabOrigin` in the units of the interface: both are multiplied by the zoom of the window the tab comes from (`Window.zoom()`) to place the new window, which is taken to have the same zoom. Without it, the tab of a window opened from a zoomed window was not under the pointer.
- **Tests.** `KitDockWindowsTest.testATabIsDraggedFromWindowToWindow` (middle of a group, split zone, tab slot, the last tab of a window closing it, the focus, no panel told it was removed), `testATabReleasedOverNoWindowGetsAWindowAtThePointer` (place, clamping to the display, a tab alone in its window, the events), `testTheApplicationRefusesAWindowForATab`, `testATabReleasedWhereNothingChangesStaysWhereItWas`, `testAStoppedTabDragShowsNoPlaceToLand`, `testTabsStayInTheirWindowWhenTheFamilySaysSo`, `testAnAreaOutsideTheFamilyTakesNoTabOfIt`, `testWhereTheDesktopTellsNothingATabReleasedOutsideGetsAWindowWhereTheSystemPutsIt`, `testAnEmptyCentreTakesATabOfAnotherWindow` and `testACentreLeftBareTakesATabOfAnotherWindow` (the place to land, a stopped drag, a panel the policy keeps out, the drop, the focus), `testATabOfAZoomedWindowReleasedOverNoWindowIsUnderThePointer`. In Ceramic Editor: the scenario `41-dragged-tabs` of its tour, with mouse events in Electron.
- **Upstream.** Not proposed.

### KIT-067: Dock, the close handler is asked only for panels that close

- **Component.** `glaze.kit.base.dock.DockWindows`.
- **Behaviour before (KIT-063).** When the user closed a window of a family, the close handler of the main area (KIT-052) was asked for each panel of the window, also in the default mode (`userClose = MoveToMain`) where the panels go back to the main window: an application that asks "save?" in its handler asked for panels that were not closing, and a refusal kept the window open.
- **Change.** The handler is asked only when the panels are really going to be closed (`userClose = ClosePanels`). In the default mode the window closes and its panels go back to the main window without anybody being asked.
- **Tests.** `KitDockWindowsTest.testTheUserClosesAWindowAndItsPanelsComeBack` (the handler is not called, even one that would refuse), `testTheUserClosesAWindowAndItsPanelsCloseWhenTheApplicationSaysSo` (each panel asked).
- **Upstream.** Not proposed.


### KIT-068: Dock, tabs with rounded top corners

- **What.** `DockSkin.setTabTopRadius(radius, cx)` rounds the two top corners of the tabs of every group. 0, the default, keeps them square, as in the original. `tabTopRadius()` reads it back.
- **Why.** An application that draws its tabs as rounded ones (the Ceramic editor, from its mockups) had no way to ask for it: the radius of a tab came from the variant of its bar, and the bars of a dock have the default one.
- **How.** The radius is a setting of the skin shared by the areas of a family (`SkinShared.tabTopRadius`, taken over by `takeSettings`). `TabGroupSkin.renderTabs` gives it to each tab with `Tab.topRadius(radius)`, which wins over the corners of the variant. A selected tab with rounded top corners is drawn as its outline with its ground inside: the tab itself has the color of what outlines it (its top accent, KIT-039, or its side borders), and its ground is the same shape laid inside, smaller by the width of the outline on the sides and at the top, with corners tighter by that width. The two curves of a corner have the same center, so the outline has the same width all along. On a square tab the outline is made of straight lines (two side borders and a bar along the top), which on a rounded tab stopped at the corners and drew a square around a round ground; a path stroked over the ground was tried first and did not sit exactly on its edge. The side borders keep their room and turn transparent.
- **Tests.** `KitDockAdditionsTest.testTheTabsOfADockCanHaveRoundedTopCorners`: the rounded ground; the accent is a bar on a square tab, and on a rounded tab one shape as large as the tab with the ground one pixel inside it.

### KIT-069: Waveform, a new component

- **What.** `glaze.kit.audio.Waveform` draws the shape of a sound: one column for each slice of the part shown, from the lowest to the highest sample of the slice. It asks `peaks(columns, start, end)` for what it shows, `start` and `end` being shares of the whole sound, so that a view that zooms and scrolls only changes `range(start, end)`. `bar` and `gap` turn the columns into spaced bars (the look of a small preview), `played` tints what is before a position, `reach` leaves room above and under.
- **Why.** An audio tool shows sounds at every size, from a row of a list to a zoomable editor. The kit had no way to draw one, and each caller painted its own quads.
- **How.** A canvas that paints one quad for each column. The component keeps no sample: the caller owns the peaks and their cache. `Waveform.columnsIn` and `Waveform.column` give the count of columns of a width and the place of a column in a height; a silent slice keeps a line one pixel high.
- **Tests.** `KitAudioAdditionsTest`: `testAWaveformAsksForOneSliceForEachColumn`, `testAWaveformOfBarsLeavesAGapAndTintsWhatWasPlayed`, `testASilentSliceOfAWaveformStillShowsALine`.

### KIT-070: TimeRuler, a new component

- **What.** `glaze.kit.audio.TimeRuler` is a ruler of time above a view that scrolls and zooms: `start` is the time at its left edge, `scale` the pixels of a second. Without a tempo it names round times (a step of 1, 2 or 5 times a power of ten, minutes as `1:05`), each step cut by small marks. With `tempo` and `beatsPerBar` it counts bars, with a small mark at each beat while the beats have room. `onSeek` tells the time under the pointer on a press and while it is dragged.
- **Why.** The editors of a sound and of a music need the same ruler, in seconds for one and in bars for the other.
- **How.** `TimeRuler.ticks` computes the marks (place, time, name) from the scale alone, so the names never touch: the step between two names is the smallest that leaves `spacing` pixels (64 by default). The marks are painted by a canvas, the names are elements laid out from the width of the last frame.
- **Tests.** `KitAudioAdditionsTest`: `testARulerOfSecondsNamesRoundTimes`, `testARulerWithATempoCountsBars`, `testAPressOnARulerTellsTheTimeUnderThePointer`.

### KIT-071: LevelMeter, a new component

- **What.** `glaze.kit.audio.LevelMeter` shows the level of a sound that plays: a bar that follows `level`, a line at `peak`, and a light that is on while `clipped`, with `onClipClick` to put it out. Vertical by default, `horizontal(true)` lays it down. The bar is in decibels (its empty end at `floor`, -48 dB by default, so half of it is 24 dB under full scale) unless `linear(true)`; it turns to a hot color 6 dB under full scale.
- **Why.** A mixer shows a meter on each bus. `Progress` has neither the scale, nor the held peak, nor the light.
- **How.** The component only shows what it is given: measuring the level, holding the peak and remembering that it clipped are the caller's, which knows the clock. `LevelMeter.share` maps an amplitude to a share of the bar.
- **Tests.** `KitAudioAdditionsTest`: `testAMeterFillsByDecibels`, `testAMeterShowsTheLevelThePeakAndTheClipLight`, `testAMeterCanLieDown`.

### KIT-072: Knob, a new component

- **What.** `glaze.kit.audio.Knob` is a rotary knob for a value between two bounds: an arc of 270 degrees filled up to the value, and a mark that points at it. It is turned by dragging up and down (`travel` pixels for the whole range, 150 by default, ten times as much with Shift), a double click gives back `defaultValue`, `bipolar(true)` fills the arc from the middle of the range. `onChange` at each move, `onRelease` when the pointer is released, as a `Slider`.
- **Why.** The settings of an effect are many small values side by side: sliders take too much room, and a number alone does not show where a value is in its range. `AngleDial` (KIT-037) is for an angle, without bounds.
- **How.** The gesture follows `AngleDial`: a drag value of its own, the value of the gesture kept apart from the value shown so that a step does not eat small moves. The arcs are stroked paths of short straight pieces.
- **Tests.** `KitAudioAdditionsTest`: `testAKnobHasTheSizeOfItsSize`, `testAKnobIsTurnedByDraggingUpAndDown`, `testAKnobSettlesOnItsStepAndInItsRange`, `testADisabledKnobDoesNotTurn`.

### KIT-073: Dock, the buttons at the start of a tab bar without the line on their right

- **Component.** `glaze.kit.dock.DockSkin`, `glaze.kit.dock.TabGroupSkin`.
- **Behaviour of the original.** The buttons at the start of a tab bar (the ones that open and close the left and bottom docks) have a border on their right, which sets them apart from the first tab.
- **Addition.** `DockSkin.setLeadingSeparator(false, cx)` leaves that border out, as `setToolbarSeparator(false, cx)` (KIT-059) does at the other end of the bar. With rounded tabs (KIT-068) the line stands alone between the buttons and a tab that is not selected.
- **Default.** The line is drawn, as before.
- **Scope.** None.
- **Tests.** `KitDockAdditionsTest.testTheButtonsAtTheStartOfABarGoWithoutTheLineOnTheirRight`.
- **Upstream.** Not proposed.

### KIT-074: Dock, a dragged tab lands in the slot under the pointer

- **Component.** `glaze.kit.dock.TabGroupSkin`.
- **Behaviour of the original.** A tab hovered by a dragged panel draws a line on its left, wherever the pointer is on it, and the panel dropped there takes that tab's index. Since the panel is first taken out of its group, a tab dropped on the tab right after it moves one tab further than the line showed. The space after the last tab is lit instead of showing a line.
- **Change.** As in VS Code (and Loreline Writer): the slot is the one before the first tab whose middle is right of the pointer, or the one after the last tab, and a 2 px line in the theme's `dragBorder` is drawn there over the strip. A panel of the group dropped right before or right after its own tab stays where it is (the index is counted once the panel is out). A panel of another group dropped after the last tab is still added without being shown, as gpui-kit does with that space. Host-owned drags (`AnyDrag`) are unchanged.
- **Default.** Always on.
- **Scope.** The tab bars of the dock skin. Splits and the drop placeholder over the panels are unchanged.
- **Tests.** `ComponentDockIntegrationTest`: `testATabDroppedNextToItselfStaysWhereItIs`, `testATabLandsOnTheSideOfTheTabThePointerIsOn`, `testATabDroppedAfterTheLastOneBecomesTheLast`, `testTheInsertionLineFollowsThePointer`.

### KIT-075: Dock, a tab bar that reveals a clicked tab only when it is cut

- **Component.** `glaze.kit.dock.DockSkin`, `glaze.kit.dock.TabGroupSkin`, `glaze.kit.dock.SkinShared`, with the reveal of KIT-033 (`TabRevealMode.Nearest`).
- **Behaviour of the original.** A tab bar of the dock reveals a clicked tab the way `TabBar` does by default: for the last tab, the strip goes to its end, the empty space after the tabs (where a panel is dropped, at least 64 px wide) included. In a bar that has just enough room for its tabs, a click on the last one scrolls the first ones out of view.
- **Addition.** `DockSkin.setTabRevealNearest(true, cx)`: the tab bars of the dock use `TabRevealMode.Nearest`, and a clicked tab is scrolled only when it is cut, by the least distance that shows it whole.
- **Default.** Off: the reveal of the original.
- **Scope.** None.
- **Tests.** `KitDockAdditionsTest.testADockMayRevealOnlyATabThatIsCut`: at the widest left dock where a click on its last tab scrolls the strip by default, the first tab stays in view with the nearest reveal; a wide dock does not move either way.
- **Upstream.** Not proposed.

### KIT-076: Theme, the look of menus and of popup surfaces

- **Component.** `glaze.kit.theme.Theme`, `glaze.kit.ThemeStyled` (`popoverRing`, `popoverInk`, `popoverShadow`), `glaze.kit.menu.PopupMenu`.
- **Behaviour of the original.** A popup surface (a menu, the list of a select, a popover) has a hairline of a tenth of the foreground and a shadow of a tenth of black: on a dark theme neither shows. The items of a menu are in `text-sm` on rows of 26 px (20 for a small menu), and a separator is a line of 2 px from one side of the menu to the other.
- **Addition.** Five values of the theme, null by default: `popoverRing` (the color of the hairline), `popoverShadowInk` (how dark the shadow is), `menuTextSize`, `menuItemHeight` (in pixels), and `menuSeparatorInset` (the separator becomes a line of 1 px, of the color of the hairline, that stops that far from the sides).
- **Default.** Null: the look of the original.
- **Scope.** Every surface drawn with `popoverStyle` or `popoverShadow`, and every `PopupMenu` (context menus, dropdown menus, submenus).
- **Tests.** `KitPopupLookAdditionsTest`: `testTheRingAndTheShadowOfAPopupSurfaceAreThoseOfTheOriginalUntilTheThemeSetsThem` (the five values are null, the ring and the ink are those of the original, then those the theme sets), `testAThemeSetsTheHeightAndTheTextSizeOfMenuItems`, `testAThemeMakesTheSeparatorOfAMenuAThinLineOfTheColorOfTheRing`.
- **Upstream.** Not proposed.

### KIT-077: Popover, opens on the other side of its trigger when it does not fit

- **Component.** `glaze.kit.base.Positioner` (`flipsAround`, `flipped`), `glaze.kit.base.Popup.flip`, `glaze.kit.base.Popover.flip`, `glaze.kit.popover.Popover.flip`.
- **Behaviour of the original.** A popover is anchored by a corner and clamped into the window: one that opens below a trigger near the bottom of the window is pushed up over the trigger.
- **Addition.** A corner-anchored popup below (or above) its trigger goes above (or below) it when it does not fit on the side asked for and fits on the other one, or has more room there. It keeps its horizontal anchor, then is clamped as before.
- **Default.** On for `glaze.kit.popover.Popover` (and so for `DropdownMenu`), unless it has an arrow, which is drawn for the anchor asked for: a default of the original changed, for every app, since a popover that covers the field or the button it comes from is a defect wherever it happens. `flip(false)` gives the clamp of the original. Off for `glaze.kit.base.Popup` and `glaze.kit.base.Popover`.
- **Scope.** Popovers that fit on the side they ask for are unchanged.
- **Tests.** `KitPopupLookAdditionsTest`: the strategy alone (`testAPopupThatFitsOnTheSideAskedForStaysThere`, `testAPopupThatDoesNotFitBelowGoesAboveItsTrigger`, `testAPopupThatDoesNotFitAboveGoesBelowItsTrigger`, `testAPopupThatFitsOnNoSideGoesWhereThereIsMoreRoom`), and a popover drawn in a window (`testAPopoverOpensAboveATriggerAtTheBottomOfTheWindow`, `testAPopoverWithRoomBelowOpensBelow`, `testAPopoverToldNotToFlipIsClampedOverItsTrigger`). No test of the original asserted the clamp over the trigger: none had to change.
- **Upstream.** Not proposed.

### KIT-078: Command, a long label is truncated, and the line under the field takes a color

- **Component.** `glaze.kit.command.Command.dividerColor`, `glaze.kit.command.CommandState`.
- **Behaviour of the original.** The label of an item longer than its row is clipped at the edge, under the keybinding. The line between the search field and the list has the border color of the theme.
- **Addition.** The default content of an item truncates its label with an ellipsis. `Command.dividerColor(color)` sets the color of the line under the field (a command laid in a dialog gives the ground of the dialog).
- **Default.** The truncation is always on: a default of the original changed (a label cut in the middle of a letter under the keybinding was a defect for every app). The line keeps the border color.
- **Scope.** Items with a custom child are unchanged. The least width of an item is unchanged (the tests of the original that measure it pass as they were).
- **Tests.** `KitPopupLookAdditionsTest.testALongLabelOfACommandIsTruncated`, `testTheLineUnderTheFieldOfACommandTakesAColor`.
- **Upstream.** Not proposed.

### KIT-079: Dock, the preview of a dragged panel is opaque, and dimmed where the panel is refused

- **Component.** `glaze.kit.dock.DragPanelPreview`, `glaze.kit.base.dock.DragPanel` (`isRefused`), `glaze.kit.base.dock.TabGroup.onPanelDragMove`.
- **Behaviour of the original.** The preview is the tab at 75 % of opacity, with the border of the theme: its title is read through what is under it, and nothing tells that a group keeps the panel out (KIT-050, KIT-066).
- **Change.** The preview is on the ground of a popover, with its hairline and its shadow (KIT-076). A group that keeps the panel out marks the drag as refused while the pointer is over it, and the title of the preview is dimmed until the pointer is over a group that takes the panel or leaves the group that refused it: the drag remembers which group marked it (`refusedBy`), and that group alone takes the mark back when the pointer is no longer over it. An empty centre that keeps the panel out (KIT-051) marks the drag the same way.
- **Default.** A default of the original changed, for every app: a title at 75 % of opacity over the tabs and the content it is dragged across is hard to read whatever the app, and the opaque preview takes its ground, its hairline and its shadow from the theme of the app (those of its popovers), not from a look of its own. Without a policy that keeps panels out (KIT-050, KIT-066) nothing is ever refused and the title is never dimmed.
- **Scope.** The preview only: where a panel lands is unchanged.
- **Tests.** `KitDockAdditionsTest.testAGroupThatKeepsAPanelOutMarksItsDragAsRefused` (refused over a group that keeps the panel out, the clone the preview holds knows it, not refused again over a group that takes it, nor once the pointer left the group that refused it, while another group the pointer is not over leaves the mark alone). The look of the preview is seen on the captures of the editor (a document over a side dock).
- **Upstream.** Not proposed.

### KIT-080: TimeRuler, the names of the marks follow the width of the ruler

- **Component.** `glaze.kit.audio.TimeRuler` (KIT-070, a component of the port).
- **Before.** The names of the marks are elements laid out from the width the ruler had in the last frame, and the ruler asked for another frame only while it had no width yet. A ruler drawn narrow then given more room (a panel laid out again, a window resized) kept names up to its old width: its marks went to its right edge, its names stopped before.
- **Change.** The ruler asks for another frame whenever the width it is drawn at is not the one its names were laid out for.
- **Default.** Always on: a fix, for every app.
- **Scope.** A ruler whose width does not change draws as before.
- **Tests.** `KitPopupLookAdditionsTest.testTheNamesOfATimeRulerFollowItsWidth`.
- **Upstream.** None: the component is the port's own.

### KIT-081: Kbd, the ground of a key cap comes from the theme

- **Component.** `glaze.kit.theme.Theme.kbdBackground`, `glaze.kit.kbd.Kbd`.
- **Behaviour of the original.** A key cap is drawn on the muted background of the theme. In a theme whose popup surfaces have that same background, the cap of a shortcut shows only on the row of a command palette that is lit (whose ground is the accent), and is a bare text on the others.
- **Addition.** `Theme.kbdBackground`: the ground of a key cap when it is set. A veil of the foreground shows on the ground of a popup as on a lit row.
- **Default.** Null: the muted background of the original.
- **Scope.** Every `Kbd` with its appearance on (the command palette, the shortcuts of a menu drawn with it). The outline style keeps its own ground.
- **Tests.** `KitPopupLookAdditionsTest.testAThemeGivesTheGroundOfAKeyCap` (null by default and nothing drawn in the color, then one ground in the color the theme gives).
- **Upstream.** Not proposed.

### KIT-082: TimeRuler, a ground behind the names of the marks

- **Component.** `glaze.kit.audio.TimeRuler.labelGround` (KIT-070, a component of the port).
- **Before.** The name of a mark is a text without a ground: a playhead an app draws across the ruler goes through the digits it passes.
- **Addition.** `labelGround(color)` draws each name on a ground of that color. An app that draws its playhead before the ruler gives the color the ruler is on, and the line goes under the names.
- **Default.** None: the names have no ground, as before.
- **Scope.** The names only: the marks are painted as before.
- **Tests.** `KitPopupLookAdditionsTest.testTheNamesOfATimeRulerTakeAGround` (nothing drawn in the color by default, one ground a name once it is set).
- **Upstream.** None: the component is the port's own.

### KIT-083: Popover, stays on the side it opened on while it fits there

- **Component.** `glaze.kit.base.Positioner` (`flippedKeeping`, `otherSide`, `flipsAround`), `glaze.kit.base.Popup` (`FlipMemory`, kept in `PopupAnchorState`).
- **Before.** A popup that flips (KIT-077) chooses its side at each frame from its size of the moment: a popover that opened above its trigger for lack of room below goes back below as soon as its content gets short enough (a list narrowed by a search), and jumps across its trigger while the user types.
- **Addition.** The side is chosen when the popup opens and kept while it is open. At each frame the popup is first tried on the side it is on, and changes side only when it no longer fits there and fits, or has more room, on the other one. Closing it forgets the side.
- **Default.** Changed for every popup that flips (`glaze.kit.popover.Popover` and `DropdownMenu` by default since KIT-077, `Popup.flip(true)` and `base.Popover.flip(true)`): a default of KIT-077 changed, for every app, since a popup that moves to the other side of its trigger while it is used is a defect wherever it happens. A popup still never covers its trigger while one of the two sides has room for it. Popups that do not flip are unchanged.
- **Scope.** Only the frames after the first one of an open popup whose size changed.
- **Tests.** `KitPopupLookAdditionsTest`: `testAPopupThatWentAboveStaysThereWhenItGetsShorter`, `testAPopupKeptOnASideLeavesItWhenItNoLongerFitsThere`. The tests of KIT-077 pass unchanged.
- **Upstream.** Not proposed.

### KIT-084: ContextMenu, a menu that opens under its element

- **Component.** `glaze.kit.menu.ContextMenu` (`below`), `glaze.kit.tab.Tab` (`contextMenuBelow`), `glaze.kit.dock.DockSkin` (`setTabMenuBelow`).
- **Behaviour of the original.** A context menu opens with its top left corner at the pointer. On a small element (a tab, a tag, a button of a bar) the menu then covers the element it is about: its name is cut by the edge of the menu and one no longer sees what the menu acts on.
- **Addition.** `below(gap)` opens the menu under the element, lined up with its left edge, `gap` pixels below it (4 by default). It goes above the element when it does not fit below, and keeps its side while it is open, as a popover does (KIT-077, KIT-083): the element stays in view either way. `Tab.contextMenuBelow(gap)` does the same for the menu of a tab, and `DockSkin.setTabMenuBelow(gap, cx)` for the menus of the tabs of a dock (KIT-061).
- **Default.** None: a menu opens at the pointer, as in the original. Not made the default: on a large element (a row of a list, a canvas) the pointer is the right place, and only the app knows which of its elements are small ones.
- **Scope.** Where the menu is placed. What opens it, its content and its look are unchanged.
- **Tests.** `KitPopupLookAdditionsTest`: `testAContextMenuOpensAtThePointerByDefault`, `testAContextMenuToldSoOpensUnderItsElement`, `testAContextMenuUnderAnElementAtTheBottomOfTheWindowGoesAboveIt`.
- **Upstream.** Not proposed.

### KIT-085: Dock, docks that may lose their last panel, and take no room once empty

- **Component.** `glaze.kit.base.dock.DockArea` (`setDocksEmptiable`, `areDocksEmptiable`, `isDockHidden`, `renderDock`, `reconcile`), `glaze.kit.dock.TabGroupSkin.dockToggleButton`.
- **Behaviour of the original.** The last panel of a dock stays in place: its tab can be neither dragged out nor closed (its group is told it is alone), so that a dock is never left as an empty column. An app can still take the panel away itself (`closePanel`, a panel moved to another window): the dock then stays open at its size with nothing in it, and its collapse button still shows.
- **Addition.** `DockArea.setDocksEmptiable(true, window, cx)` treats the last panel of a dock as any other: it is dragged and closed like the others (and has its close button when the skin shows them). A dock left without a visible panel takes no room at all, neither its column nor the strip a closed bottom dock keeps, and its collapse button is not drawn: the centre gets its room. While a panel is dragged the empty dock is drawn again at its size, so that the panel can be dropped in it, and a panel put back in it brings it back for good. `isDockHidden(placement, cx)` tells whether a dock is left out of the frame.
- **Default.** None: off, the last panel of a dock stays as in the original. Not made the default: an app that has no other way to bring a closed panel back (a menu that lists its panels) would let its users empty a dock for good.
- **Scope.** The side and bottom docks. The centre has its own switch (KIT-051).
- **Tests.** `KitDockAdditionsTest.testTheLastPanelOfADockStaysUnlessTheDocksMayBeEmptied` (not closable nor draggable by default and the close refused, closable and draggable once turned on, the emptied dock hidden and the centre at the edge of the area, shown again while a panel is dragged, back at its size once a panel is put in it).
- **Upstream.** Not proposed.

### KIT-086: Dock, a hidden close button that keeps no room

- **Component.** `glaze.kit.dock.DockSkin` (`setHiddenCloseButtonKeepsRoom`), `glaze.kit.dock.TabGroupSkin`.
- **Behaviour of the original.** None: the close button on hover is itself an addition (KIT-047), which keeps the room of a hidden button so that the tabs never move. Each inactive tab then has an empty slot after its name: the names are not spaced evenly, and the gap between two names changes with the tab that is active.
- **Addition.** `DockSkin.setHiddenCloseButtonKeepsRoom(false, cx)`: the button of an inactive tab is not laid out until the pointer is over the tab. The tab is its name between two equal paddings, and grows by the width of the button while the pointer is over it (the tabs after it move by that much). The tab group is rendered again when the pointer enters or leaves such a tab.
- **Default.** None: `true`, the room is kept, as KIT-047 does. Not made the default: tabs that never move under the pointer are the safer choice, and an app picks even spacing knowingly.
- **Scope.** Only with `setCloseButtonOnHover(true)`. The active tab always shows its button.
- **Tests.** `KitDockAdditionsTest.testAHiddenCloseButtonMayKeepNoRoom` (the active tab as wide as before, the inactive ones narrower, one button laid out, the button and the width back under the pointer, gone again when it leaves).
- **Upstream.** Not proposed.

### KIT-087: Dock, the spinner of a busy tab

- **Component.** `glaze.kit.dock.DockSkin` (`setTabBusy`), `glaze.kit.dock.TabGroupSkin`.
- **Behaviour of the original.** A tab shows the title of its panel and its close button. A panel that wants to tell it is working can only add a spinner to its title: the tab grows while the work lasts, and the tabs after it move each time the work starts or ends.
- **Addition.** `DockSkin.setTabBusy(provider, cx)`: `provider` is asked for each tab that is drawn, with the id of its panel, and answers whether the tab is busy. A busy tab draws a small spinner (XSmall, in the muted foreground) in the slot of its close button, and the button comes back while the pointer is over the tab: the width of the tab does not change. A tab without a close button gets the same slot for its spinner. A tab whose hidden button keeps no room (KIT-086) draws no spinner until it is the active one.
- **Default.** None: `null`, no tab is busy.
- **Scope.** The tabs of a dock. Not drawn in a collapsed strip.
- **Tests.** `KitDockAdditionsTest.testABusyTabDrawsASpinnerWhereItsCloseButtonIs` (none by default, a spinner inside the bounds of each button with the tabs at their width, the active tab only when hidden buttons keep no room, a slot of its own without close buttons).
- **Upstream.** Not proposed.

### KIT-088: Switch, a ring only for a focus that came from the keyboard

- **Component.** `glaze.kit.theme.Theme` (`focusRingKeyboardOnly`), `glaze.kit.switch_.Switch`.
- **Behaviour of the original.** A focused switch draws its focus ring whatever gave it the focus. A switch clicked with the mouse keeps its ring until something else takes the focus, and it is then the most visible thing of a form where nothing is being done.
- **Addition.** `Theme.focusRingKeyboardOnly = true`: a switch draws its ring (the theme's, or its own of KIT-032) only while the last input of its window was the keyboard, as `:focus-visible` does on the web. Clicked, it keeps no ring; reached with Tab or toggled with a key, it shows it.
- **Default.** None: `false`, the ring of the original. Not made the default: an app may want to show where the focus is after a click (a form that is filled with the keyboard afterwards).
- **Scope.** The switch. Fields keep their ring after a click: one types in them.
- **Tests.** `KitSwitchAdditionsTest.testAThemeKeepsTheRingOfASwitchForTheKeyboard` (no ring when the last input was the mouse, the ring after a key), `testByDefaultAFocusedSwitchHasItsRingWhateverTheLastInput`.
- **Upstream.** Not proposed.

### KIT-089: Select, the rows of its list are the rows of a menu

- **Component.** `glaze.kit.searchablelist.SearchableListItemElement` (the rows of the list of a `Select` or a `Combobox`).
- **Behaviour of the original.** The rows of the list of a select are sized by the size of the select (padding and text of an input). A theme that gives the items of its menus a height and a size of text (KIT-076) has two kinds of open lists side by side: the menus, and the lists of selects with other rows.
- **Addition.** When the theme sets `menuItemHeight`, a row of such a list is that high (no vertical padding); when it sets `menuTextSize`, its text is that size.
- **Default.** None: both values are null by default, and the rows keep the size of the original.
- **Scope.** The lists of `Select` and `Combobox`, the only users of `SearchableListItemElement`.
- **Tests.** `KitPopupLookAdditionsTest.testTheRowsOfTheListOfASelectAreTheRowsOfAMenu` (40 pixels with a height of 40, the original height again without it).
- **Upstream.** Not proposed.

### KIT-090: Select, the color of the placeholder

- **Component.** `glaze.kit.select.Select` (`placeholderColor`), `glaze.kit.select.SelectState`.
- **Behaviour of the original.** The placeholder of a select is in the muted foreground, while `Input.placeholderColor` lets an input choose the color of its own. A form where an empty field says « None » in a dimmer color cannot say it the same way in a select.
- **Addition.** `Select.placeholderColor(color)`: the color of the placeholder.
- **Default.** None: `null`, the muted foreground.
- **Scope.** The placeholder only; a value picked keeps the foreground.
- **Tests.** `ComponentSelectTest.testThePlaceholderTakesTheColorItIsGiven` (the color given reaches the state, none without it).
- **Upstream.** Not proposed.

### KIT-091: Toggle, its look under the pointer

- **Component.** `glaze.kit.button.Toggle` (`hover`).
- **Behaviour of the original.** A toggle that is not pressed takes the accent ground under the pointer, the ground of a pressed one. An app whose pressed toggles are on that ground (a segmented choice in a well) shows two pressed toggles while the pointer is over another one.
- **Addition.** `Toggle.hover(f)`: the look of the toggle under the pointer while it is not pressed, in place of the accent ground and text.
- **Default.** None: `null`, the accent of the original.
- **Scope.** A toggle that is not pressed and not disabled, as in the original.
- **Tests.** `KitButtonAdditionsTest.testAToggleTakesTheLookItIsGivenUnderThePointer`, `testAPressedToggleKeepsItsGroundUnderThePointer`.
- **Upstream.** Not proposed.

### KIT-092: Select, Combobox and DatePicker drop at the gap of a popover

- **Component.** `glaze.kit.popover.Popover.dropdownPositioner` (the lists of `Select`, `Combobox`, `DatePicker`).
- **Behaviour of the original.** The list of a select opens 6 pixels under its field, while a popover and a dropdown menu open a quarter of a rem (4 pixels) under their trigger. Two lists opened from two fields of the same form stand at two distances.
- **Deviation.** The list of a select, a combobox or a date picker opens 4 pixels under its field, the gap of a popover at the default rem.
- **Default.** Changed, for every app: one distance between a surface and what opened it, whatever opened it. The 2 pixels it gives back also keep the list closer to the field it belongs to.
- **Scope.** The three dropdown surfaces; a popover keeps its own `offset`.
- **Tests.** `ComponentOverlaysTest.testADropdownSettlesAtTheGapOfAPopover` (settled 4 pixels under the trigger). `testTheEnterMotionStartsOverEveryTimeTheDropdownOpens` unchanged.
- **Upstream.** Not proposed.

### KIT-093: Toggle, the key of an action in its tooltip

- **Component.** `glaze.kit.button.Toggle` (`tooltipWithAction`).
- **Behaviour of the original.** A toggle's tooltip is a text only; a button can show the key binding of an action at the right of its text (`Button.tooltipWithAction`), a toggle cannot. A tool of a toolbar made of toggles cannot tell its key the way a button next to it does.
- **Addition.** `Toggle.tooltipWithAction(text, action, context)`: the tooltip `text`, with the key binding of `action` (looked up in the key context `context`, or among the bindings without one when null) at its right, as `Button.tooltipWithAction` draws it.
- **Default.** None: a toggle without it has the text tooltip of the original.
- **Scope.** The managed tooltip of the toggle (`ComponentTooltip`), the same as for a button.
- **Tests.** `KitButtonAdditionsTest.testAToggleTooltipCarriesTheKeyOfItsAction`.
- **Upstream.** Not proposed.

### KIT-094: TabBar, a strip whose tabs all fit goes back to its start

- **Component.** `glaze.kit.tab.TabBar` (`rewindWhenAllFit`), so every tab bar of the dock.
- **Behaviour of the original.** The strip keeps its scroll offset whatever happens next. A click on the last tab scrolls it to its very end, the empty space after the tabs included, which hides the start of the first tab even when every tab has room; a tab closed or a bar made wider leaves the strip scrolled. A tab is then shown cut for no reason.
- **Deviation.** When no reveal is running and the last tab ends inside the view at offset 0 (as the last frame laid them out), the strip goes back to offset 0 at its next render, and a reveal asked for in such a strip goes to 0. A strip that needs scrolling keeps its offset, wheel included.
- **Default.** Changed, for every app: a cut tab always means that the tabs do not all fit. `rewindWhenAllFit(false)` gives the original back.
- **Scope.** The horizontal offset of the strip of tabs. A strip resized without a render of its bar (rare: a dock is drawn again while it is resized) is put back at its next render.
- **Tests.** `KitTabAdditionsTest.testAStripWhoseTabsAllFitStaysAtItsStart`, `testWithoutRewindTheStripStaysWhereItWas`, `testAStripThatDoesNotFitKeepsItsScroll`; `KitDockAdditionsTest.testADockMayRevealOnlyATabThatIsCut` updated (the default reveal no longer scrolls a strip whose tabs fit).
- **Upstream.** Not proposed.

### KIT-095: Dock, one line in the menu of a group

- **Component.** `glaze.kit.dock.DockSkin` (`setMenuLineBeforeCloseOnly`), the menu of the « ... » button of a group (`TabGroupSkin`).
- **Behaviour of the original.** The menu draws a line before Zoom In and another before Close. With one entry from the panel (Move to New Window), each entry stands alone between two lines, and the menu reads heavier than the menu of a tab that lists the same actions.
- **Addition.** `setMenuLineBeforeCloseOnly(true)`: Zoom In follows the entries of the panel, and the only line is before Close, the entry that takes the panel away.
- **Default.** None: off, the two lines of the original.
- **Scope.** That menu only.
- **Tests.** `KitDockAdditionsTest.testTheMenuLineAndTheBandsOfTheTabBarsAreOffByDefault`, `testTheTabBarsOfADockAreBandsTooltipsKeepClearOf` (the setting reaches the skin).
- **Upstream.** Not proposed.

### KIT-096: Tooltips keep clear of the bands an application marks

- **Component.** `glaze.kit.base.ClearBands` (new), `glaze.kit.base.Positioner` (`clearOfBands`), `TooltipPositioner` (the managed tooltips of buttons and toggles), `glaze.kit.dock.DockSkin` (`setTabBarsKeptClear`).
- **Behaviour of the original.** A tooltip opens above its button when it fits there, else below, else on the side with more room; it only knows the window. The tooltip of a button just under a tab bar covers the tabs, and the one of a button under a top bar covers that bar.
- **Addition.** `ClearBands.mark(element, key)` makes an element a band that tooltips keep clear of, for as long as it is drawn (its bounds live in the element state of the element). A side-placed positioner with `clearOfBands()` keeps its side unless it covers a band; it then takes the other side when the popup fits there and covers less of the bands there (so the side that covers least when both cover one). A band that holds the centre of the trigger does not count. `TooltipPositioner` turns it on. `DockSkin.setTabBarsKeptClear(true)` marks the tab bars of the dock and the title bar of a lone panel.
- **Default.** Without a marked band nothing changes, and nothing is marked by default (`setTabBarsKeptClear` is off): tooltips are placed as in the original.
- **Scope.** Placements above and below the trigger; a popover, a menu or a select is not moved by the bands.
- **Tests.** `BaseOverlaysTest.testATooltipThatWouldCoverABandGoesToTheOtherSide`, `testATooltipClearOfTheBandsKeepsItsSide`, `testBetweenTwoBandsATooltipTakesTheSideThatCoversLess`, `testTheBandThatHoldsTheTriggerDoesNotCount`, `testABandDoesNotMoveATooltipToASideWhereItDoesNotFit`, `testWithoutBandsAPositionerKeepsTheSideOfGpuiKit`; `KitDockAdditionsTest.testTheTabBarsOfADockAreBandsTooltipsKeepClearOf`. `KitDockAdditionsTest.testMarkingTheTabBarsAsBandsChangesNothingThatIsDrawn`: the frame is the same with and without the bands (the element that marks a band is a column, so the boxes of the buttons of a strip still fill its height).
- **Upstream.** Not proposed.

### KIT-097: Div, a tooltip builder may answer null

- **Component.** `glaze.Div.tooltip` and `hoverableTooltip` (`Interactivity`).
- **Behaviour of the original.** The builder of a tooltip always answers a view: an element either always has a tooltip or never has one, decided when it is drawn. A text cut with « … » that tells its whole self in a tooltip shows it also when it is not cut, repeating what is already read.
- **Addition.** The builder may answer null when the pointer has rested on the element: no tooltip shows that time (it is asked again at the next rest). A text can then tell its whole self only when its layout cut it.
- **Default.** None: a builder that answers a view behaves as in the original.
- **Scope.** The tooltips of `Div` (`tooltip`, `hoverableTooltip`); the managed tooltips of the kit are not concerned.
- **Tests.** `DivInteractivityTest.testABuilderThatAnswersNullShowsNoTooltip`.
- **Upstream.** Not proposed.

### KIT-098: Settings, the selected group named in the header of its page

- **Component.** `glaze.kit.setting.Settings` (`groupInTrail`), `SettingPage`, `SettingGroup`, `RenderOptions` (`withGroupInTrail`, `groupInTrail`).
- **Behaviour of the original.** The header of a page writes the title of the page, whatever group of it is selected in the sidebar, and each titled group writes its title over its items in a small muted line. A page whose items are larger than that line reads upside down (the group title is smaller than what it heads), and the header says « Appearance » while the sidebar and the list are on « Mode colors ».
- **Addition.** `Settings.groupInTrail(on)`: the header writes the page, then `›`, then the title of the selected group in semibold (`Appearance › Mode colors`), following the selection as the list scrolls; a titled group then shows only its description over its items. A group without a title, or the page itself, leaves the header on the page title alone.
- **Default.** Off: the header writes the page title, and each group its own title, as in the original.
- **Scope.** The header of the pages and the heading of the groups of `Settings`; the sidebar is not changed.
- **Tests.** `ComponentSettingTest.testTheSelectedGroupIsNamedInTheHeaderWithGroupInTrail` (what the header writes, on and off, for a titled group, an untitled one and the page), `ComponentSettingTest.testGroupInTrailLeavesTheTitleOffTheGroup` (the items of a titled group come up without its title line).
- **Upstream.** Not proposed.

### KIT-099: No tooltip over an open menu

- **Component.** `glaze.Window` (`holdTooltipsWhileFocused`, `tooltipsHeld`), `glaze.DispatchTree.hasFocusable`, `glaze.Interactivity` (tooltips of `Div`), `glaze.kit.base.Tooltip.TooltipOverlay` (managed tooltips), `glaze.kit.menu.PopupMenu`.
- **Behaviour of the original.** A menu does not hide tooltips. A right click on an element that has a tooltip opens its context menu at the pointer, and the tooltip of the element, still hovered, opens over the menu a moment later and hides the start of its first item (« Reset to default » read « fault »).
- **Change.** A focus handle can hold tooltips back while it has the focus or contains it, as long as the element it tracks is drawn: no tooltip opens then, and none is painted. Every `PopupMenu` (context menus, dropdown menus, submenus) holds them from the frame it is drawn: no tooltip shows while a menu is open, and the tooltips come back once it is closed. A handle that has lost the focus is forgotten; a menu closed without giving the focus back holds nothing, since it is no longer drawn.
- **Default.** Changed: every menu of every app holds tooltips back. Better for every app: a tooltip over an open menu only hides what the menu offers, and native menus behave the same.
- **Scope.** Tooltips of `Div` and the managed tooltips of the kit (buttons, toggles). Popovers do not hold tooltips back.
- **Tests.** `ComponentMenuTest.testAnOpenMenuHoldsTooltipsBack` (held once the context menu is open, not before, not after Escape), `DivInteractivityTest.testAHolderThatIsNotDrawnHoldsNoTooltipBack` (a focused holder that is not drawn holds nothing and the tooltip shows).
- **Upstream.** Not proposed.

### KIT-100: Dock, an empty group takes a dropped panel whole

- **Component.** `glaze.kit.base.dock.TabGroup` (`dropPlacementAt`, `insertTargetAt`, `onPanelDragMove`, `onItemDragMove`), `DockArea.insertTargetAt`.
- **Behaviour of the original.** A panel dragged over a group splits it on the edge the pointer is near, and goes in as a tab in its middle. A group without a visible panel (a dock emptied while the docks may be emptied, KIT-085, drawn again during the drag) is split the same way: only the half of it near the pointer lights up, and one cannot tell whether the panel will take the whole dock or half of it.
- **Change.** A group with no visible panel has nothing to split beside: wherever the pointer is in it, the panel goes in as its tab, and the whole group lights up.
- **Default.** Changed for empty groups only, which the original never shows during a drag; a group with panels is split as before.
- **Scope.** Drops of panels and of host drag items on a tab group.
- **Tests.** `KitDockAdditionsTest.testTheLastPanelOfADockStaysUnlessTheDocksMayBeEmptied` (the emptied dock drawn during a drag answers a tab target near its lower edge and near its side).
- **Upstream.** Not proposed.

### KIT-101: Dock, the insertion line on the whole height of the tab bar, a plain preview

- **Component.** `glaze.kit.dock.TabGroupSkin` (`insertionLine`), `glaze.kit.dock.DragPanelPreview`.
- **Behaviour of the original (and of KIT-074, KIT-079).** The blue line that tells where a dragged tab lands between two tabs has the height of a tab; the preview that hangs on the pointer covers most of it. The preview writes the title in the colour of an inactive tab, so a preview that a place takes looks as dimmed as one that is refused.
- **Change.** The line runs from the top to the bottom of the strip of tabs. The preview writes its title in the foreground colour, and keeps the dimmed colour for a place that refuses the panel.
- **Default.** Changed: better for every app, the line shows beside the preview and an accepted drop no longer reads as refused.
- **Scope.** The dock of the component kit.
- **Tests.** `ComponentDockIntegrationTest.testTheInsertionLineFollowsThePointer` (the line is found at least as tall as a tab, at the slot under the pointer); the look of the preview is seen on the captures of the editor.
- **Upstream.** Not proposed.

### KIT-102: Button, Toggle and Switch, a tooltip built by the app

- **Component.** `glaze.kit.button.Button`, `glaze.kit.button.Toggle`, `glaze.kit.switch_.Switch` (`tooltipView`).
- **Behaviour of the original.** The tooltip of these controls is a text (with the key of an action for a button). A `Div` takes any tooltip view (`Div.tooltip(builder)`), but a control of the kit cannot: an app that wants a richer tooltip on a button (a title, a paragraph that wraps, a list of gestures) has to wrap the button in another element and lose the managed tooltip of the control.
- **Addition.** `tooltipView(builder)`: the tooltip is the view the builder answers (for example `Tooltip.element(...)`), in place of the text of `tooltip`, shown by the same managed tooltip (same placement, delay, dismissal on press). The button already had the field (`tooltipBuilder`), without a way to set it.
- **Default.** None: a control without it has the text tooltip of the original.
- **Scope.** The managed tooltip of the three controls (`ComponentTooltip.builder` for the toggle and the switch).
- **Tests.** `KitButtonAdditionsTest.testAButtonAToggleAndASwitchTakeATooltipBuiltByTheApp`, `testATooltipBuiltByTheAppChangesNothingDrawn`.
- **Upstream.** Not proposed.

### KIT-103: Dock, the tooltip of a tab given by the application

- **Component.** `glaze.kit.dock.DockSkin` (`setTabTooltip`), `TabGroupSkin`, `SkinShared`.
- **Behaviour of the original.** The tabs of the dock have no tooltip, and the application has no way to give them one.
- **Addition.** `setTabTooltip(provider)`: the provider answers the builder of the tooltip of the tab of a panel, or null for none. The tab shows it anchored to itself, with the arrow of the theme (KIT-106). A collapsed strip has none. The provider is called while the tabs render, so a tab bar that reads an observed model is drawn again when it changes (a help turned on).
- **Default.** None: without a provider, tabs have no tooltip, as in the original.
- **Scope.** The tabs of the dock of the component kit.
- **Tests.** `KitDockAdditionsTest.testTheApplicationGivesTheTooltipOfEachTab`.
- **Upstream.** Not proposed.

### KIT-104: Dock, the preview of a dragged tab hangs below the pointer

- **Component.** `glaze.Interactivity`, `glaze.Div` and `glaze.kit.tab.Tab` (`dragPreviewAt`), `glaze.kit.dock.DockSkin` (`setDragPreviewShift`), `TabGroupSkin`, `SkinShared`.
- **Behaviour of the original.** The view of a drag is drawn where the element was grabbed: the preview of a dragged tab sits on the pointer, over the tab bar it is dragged across, and covers the line that tells where the tab will go (KIT-101 made that line as tall as the bar, which was not enough).
- **Change.** `Div.dragPreviewAt(offset)`: the view of the drag the element starts shows with its top left corner at `offset` from the pointer (`AnyDrag.cursorOffset` is `-offset`), here and in the OS window of a drag that left its window (ADD-021). The render of the drag still gets the offset of the pointer in the element. The dock uses it for its tabs and the one-panel title: 12 pixels below and to the right of the pointer, so the insertion line is in sight. `DockSkin.setDragPreviewShift(shift)` changes the distance, null keeps the preview where it was grabbed. `DragPanel.dragOffset()` is still where the tab was grabbed: a tab dropped over no window gets a window placed as before; the drop placeholder starts its flight from there, a few pixels away from the preview.
- **Default.** Changed for the dock: 12 pixels (the original: where the tab was grabbed). Better for every app: the user sees where the tab goes while dragging it. `Div.dragPreviewAt` is null by default: other drags are unchanged.
- **Scope.** Every drag of a tab of the dock of the component kit.
- **Tests.** `KitDockAdditionsTest.testThePreviewOfADraggedTabHangsBelowThePointer` (default, another distance, null); `KitDockWindowsTest.testATabReleasedOverNoWindowGetsAWindowAtThePointer` updated (the OS window of the drag follows the shifted preview, the new window is placed as before).
- **Upstream.** Not proposed.

### KIT-105: Tooltip, a builder that returns nothing shows nothing

- **Component.** `glaze.kit.base.Tooltip` (`TooltipOverlay.render`).
- **Behaviour of the original.** The overlay of the managed tooltips hands what the builder of a request returns to its renderer. A builder cannot return nothing.
- **Change.** When the builder of the shown request returns null, the overlay draws nothing and has no position, as the tooltip of a `Div` does. An element can then take a managed tooltip, anchored to it and with its arrow, for a text it tells only at times (a name shown only when it is cut).
- **Default.** Unchanged for every builder that returns a view.
- **Scope.** Every managed tooltip.
- **Tests.** `BaseOverlaysTest.testBuilderThatReturnsNothingShowsNothing`.
- **Upstream.** Not proposed.

## Engine deviations (internals, no change of output)

Deviations of GPUI's internal behaviour that do not change what is drawn. They have no reference patch: the original's output is the truth unchanged, and the golden (pixels, scene dumps, cache equivalence) checks that the port still draws exactly that. `reference/verify-deviations.js` reads the `DEV-nnn` entries only.


### ENG-001: a view changed alone renders alone, in place

- **Component.** GPUI core, `Window::mark_view_dirty` and the draw (`gpui-pre` `src/window.rs:2264-2276`, `invalidate_entities` `:3613-3619`, `draw`). Port: `runtime/src/glaze/Window.hx` (in place rendering: `renderInPlace`, `amendView`, `spliceInPlace`, `remapViewStates`, `finishInPlaceFrame`; `inPlaceRendering`, `enterSharedContext`), `runtime/src/glaze/FrameSplice.hx` (new), `ViewElement.hx`, `TaffyLayoutEngine.hx` (amending the last frame's layout: `beginAmend`, `beginViewChanges`, `processViewChanges`), `LineLayoutCache.hx`, `DispatchTree.hx`; taffy `TaffyTree.matchesRelayout` (`ownFormattingContext`).
- **Behaviour of the original.** A notified view makes every ancestor view dirty (`mark_view_dirty` walks `view_path_reversed`), and the next frame renders them all again. One changed row of a list of 3000 rows renders the list, which builds its 3000 children again (placeholders of cached views) and replays their prepaint and paint ranges: the cost of a small change grows with the size of the window's content (sparse-c-3000, the port's persistent components: 7.6 ms per change after lot 8.5).
- **Change.** Decided by the owner on 2026-11-11 (plan step 8, lot 8.6). A view dirty only because of its own reads (a tracked field it read changed, `cx.notify()`, `Component.notify()`), drawn once in the last frame with default caching, renders alone: it renders, its subtree is laid out (its nodes adopted, the incremental layout of lot 8.5 settles the changes inside it; when needed its subtree is laid out again from scratch for the inputs its parent gave it), and when its root keeps the results its parent laid it out with, it is prepainted and painted in the context its ancestors gave it in the last frame (element id path, text style, content mask, element offset, opacities, rem size, image cache, dispatch path). Its new entries replace its old ones in every array of the last frame (hitboxes, tooltip requests, dispatch nodes with focus and view ids, mouse listeners, input handlers, text input regions, cursor styles, accessed element states, line layouts), at the same place in drawing and hit testing order; the scene and the tab order are made again around its operations (replayed, so draw orders are computed as in a full frame); the indices the other views recorded move with the entries (each position carries the time it was recorded). Element states it accessed before and not now are dropped, trackers of views it no longer draws stop, the tracked entities, the focus events, the input handler and the cursor follow, like at the end of a frame. Its ancestors do not render: the frame is the one a full frame would draw, since an ancestor renders the same elements while what it read is unchanged (the cache contract `glaze_verify_cache` checks).
- **When the whole frame is drawn (GPUI's rule).** The view's bounds change, or its root lays out differently for its parent (its size, the overflow or the content sizes its parent measured); its render notifies a view drawn after it (GPUI would render that view in the same frame); it was notified by an animation frame request (code written for GPUI often animates a parent from what its animated child does); it is drawn inside a view cached with a style, inside a group (`group_hover`), inside a shared context (an element handing its descendants an app global while drawing: gpui-kit's text view state, table cell and text selection scope call `Window.enterSharedContext`), or twice; it is the root; the last frame has a deferred draw that does not come from the views to render (deferred by a view that is not dirty, or nested in another deferred draw), a tooltip shown, an active drag or a dragged view drawn, a view drawn without caching or a rolled back prepaint (`ListState` transactions); the window was refreshed, drawn while clean, resized, rescaled, its rem size, root, activation or fonts changed; the inspector is open; more than 16 views are dirty, or the dirty views draw more than half of the dispatch tree (a full frame costs the same or less: each view rendered in place moves the entries drawn after it and makes the scene again). A view whose render gives way to a full frame does not render twice: the full frame takes its render. `Window.inPlaceRendering = false` turns it off.
- **Deferred draws (since 2026-11-14).** When every deferred draw of the last frame was deferred by the views to render in place (their `deferredDrawsIndex` ranges cover the whole list, `Window.deferredDrawsReplaceable`), the frame is still drawn in place: a popover or a list of suggestions drawn by a view that renders on each keystroke no longer costs a full frame. Each frame records where its deferred draws start and end in its prepaint and paint state (`Frame.deferredPrepaintStart`...). The deferred draws are prepainted and painted once, with the last view rendered in place (after its prepaint and after its paint, in the stable order by priority of a full frame), and what they record replaces what the deferred draws of the last frame recorded, removed as a whole (hitboxes, dispatch nodes, tooltip requests, element states, line layouts, listeners, input handlers, text input regions, cursor styles, tab stops, paint operations); the views those drew are invalidated and stop reacting when they are not drawn anymore. Before, each view rendered in place prepainted and painted every deferred draw of the frame again, so two views rendered in one frame, one of them opening a popover, threw (`must call request_layout before prepaint`). The views rendered before the last one paint under the deferred draws of the last frame: when the new ones hide the mouse from the tree differently (a popover appearing under the mouse), the frame is drawn whole and these views render a second time. When a view gives way to a full frame while deferred draws are pending, the views already rendered in place render again with that frame.
- **Consequence for application code.** A view must render from what it reads: GPUI also rendered an ancestor whenever a descendant changed, which hid an ancestor drawing from a child's state without being invalidated by it. Two such places were found by the checks and fixed: Cityscape's editor component renders the scrollbar and the overlay widgets of its view (`CityscapeView.notifyChanged` now notifies it too), and the sticky scroll widget set its cursor style during prepaint (GPUI's API is paint; a reused range lost it). The kit's notification stack follows its animated toasts: animation frames keep GPUI's rule. Since the readers fix (below), reading another entity's plain state with `read(cx)` is followed by its `cx.notify()`, model or view: the rule left for application code is to read through `read(cx)` (or observables) rather than through a reference kept outside the entity, and to notify after a change of a plain field.
- **One replay of the scene per frame (since 2026-11-14).** With several views rendered in place in one frame, the scene was made again once per view (two views in a 975 primitive scene replayed 1950 primitives). It is now made once for the frame (`Window.inPlaceNewScene`): each view replays the operations of the frame's scene from the end of the previous view up to its own range, then its own operations, and the last view replays the rest of the tree, before what is drawn after the tree is painted. The tab order follows the same rule when it is made again. Until the last view the frame keeps the scene and the tab order it started with, which the clean views and deferred draws reused inside the views rendered index (their indices, already moved by the views rendered before, are moved back: `Window.sceneSourceShift`). When a view gives way to a full frame, what was made so far is completed with the rest of the frame's scene first (`flushInPlaceScene`), so the full frame reuses it as before. A view whose paint range does not follow the previous view's, or deferred draws that do not follow the tree, complete the scene the same way and keep one replay per view (not met in the suites; `Window.inPlaceReplayPerView` forces it for the tests). Hit testing between the views is unchanged. If a view throws after it added to the scene being made, that scene is dropped and no view of the frame is reused by the next frame (drawn whole either way).

- **Readers of a notified entity (2026-11-11, fix of the stale readers regression).** A view cached by default renders again when an entity it accessed during its last render, prepaint or paint (read with `read(cx)` or `readWith`, updated with `update`, created) is notified, whether that entity is a model or another view of the window. GPUI renders every uncached view on every frame, so a view reading `state.read(cx).open` sees the state's `cx.notify()` at once; the port's `markViewsThatAccessed` did this for models only, and since lot 8.6 a notified view rendered alone in place, so its readers (an ancestor, a sibling: the kit's input field and search panel reading `InputBaseState`) kept a stale rendering (the search panel never appeared after Cmd+F in an application). Now `Window.drawFrame` marks the readers of every notified entity, view or not, and they render in the same frame, in place when the whole set of dirty views can (ENG-001's conditions), else whole; views cached with a style keep GPUI's rule. An entity notified while the window draws makes its readers render in that frame when they are reached after it (`promotePendingDirtyView`) and in the next frame otherwise, except the views rendering at that moment (the notify comes from their own render: the kit's inputs push their props to their state, a story fills its command palette every render). A view that only has to render again (its render wrote what it read, `invalidateViewForNextFrame`) does not render its readers. The readers are found through a reverse index kept with the accessed sets (`Window.readersByEntity`, entity id to the views that accessed it, maintained when a view's tracker starts capturing and when it stops): a notify costs O(readers), and `stillAccessed` of the in place rendering is O(1) instead of a scan of every tracker. Not followed: a plain field of another entity reached through a reference without `read(cx)` (tracker sees `@observe` fields only), and a change without `cx.notify()`; `glaze_verify_cache` reports those as stale renderings.
- **Verification.** `glaze_verify_cache` (on in the Glaze, Cityscape and loreline-cityscape unit suites): a view whose cache is reusable renders for real instead, and what it drew is compared with its cached ranges (hitboxes, cursor styles, paint operations, and the counts of dispatch nodes, tooltip requests, deferred draws, mouse listeners, input handlers, text input regions and tab stops). Since 2026-11-11 the ranges of the views drawn for real inside it are left out of both sides (`Window.beginVerifyScope`, `endVerifyScope`, `cachedRenderingDifference`): a view notified inside it changes its drawing legitimately and no longer hides the view around it (before, any view drawn for real inside made the enclosing views uncomparable, which masked the stale readers above: the kit's field rendered for real by the check created the search panel, and the frame the suite observed was right while an application's was not), and a view drawn inside it that the last frame did not draw is a change of its own render, reported. Another number of hover tests is a change of what the view draws, compared; only other answers to the same tests are a hover change (GPUI's rule, not reported). Right after each frame drawn in place, a full frame is drawn the usual way (every view renders for real and is compared with its cache, the views rendered in place are reused) and must give the same scene (operations and draw orders), hitboxes, dispatch tree, listeners, cursor styles, tab order, input handlers, element states and tracked entities (those accessed by the focus listeners of the frame drawn in place left out); it is skipped when something changed while the frame was drawn (a view notified, a scroll state moved, the focus moved). Bookkeeping that follows the paint order of a frame (the kit's text selection participants) leaves that full frame out (`Window.isVerificationFrame`), since the views rendered in place are reused in it. Known limit: a stale view whose size changes is not compared by the per view check (its context differs from the cached one); the frame comparison catches it when the frame was drawn in place. `glaze_verify_layout` checks the layout of each view rendered in place against a layout from scratch.
- **Scope.** None: no render, scene dump or behaviour log changes; the full golden (and its `glaze_inspector` and `glaze_bundled_emoji` variants) is unchanged.
- **Tests.** Port: `InPlaceRenderingTest` (32 tests, each step compared with a window drawing every view: one row of 40 renders alone, the list and the root do not; turned off; a row whose size changes renders with its ancestors, once; nested views; two rows in one frame; a row and its badge in one frame; animation frames; hit test, hover, clicks, focus, key dispatch, tab order and a tooltip after rows rendered in place; deferred draws of a row; two rows in one frame with a popover appearing; deferred draws of the views rendered in place changing, appearing, disappearing, with priorities, with views drawn by them reused or rendered; a deferred draw of another view and a nested one drawn whole; a list deferred by a view rendered on each keystroke counted in place; a popover hiding the mouse from the tree; element states dropped and created again; scrolling; random sequences of 250 steps, popovers opening and closing among them, with the recorded ranges checked after each; many frames in place keep the layout tree size; two and three views in one frame replay each primitive of the scene once (`inPlaceReplayedPrimitives`, define `glaze_debug_counters`), with a deferred draw, with a view giving way after others were rendered, each with the check and with views reused for real; random sequences with one replay per view), `StoryInPlaceTest` (the golden's cache equivalence on story pages: textarea, input, command, table, data table; each view notified alone twice over gives the frame of a full redraw without caching, the frames drawn in place compared as drawn), `ViewCacheTest` and `ComponentNotifyTest` expectations updated (the ancestors no longer render). Cityscape: `CityscapeEditorTest.testTypingRendersTheEditorAlone`. taffy: `CutoffTests` (`block_flex_item_with_own_context_*`). Readers fix: `StaleReaderTest` (32 tests: the kit's search panel after a prop, a state change, typing, Cmd+F and `openSearch`, and dialogs, in four variants, each compared with a window rendering every view; the application variant and the suite variant both fail without the fix), `CacheVerificationTest` (a notified view renders the sibling that read it, a view notified while drawing renders its readers in the next frame, a stale view around a view rendered alone is reported, a view drawing a view the last frame did not draw is reported).

## Additions without GPUI equivalent

Features Glaze adds to GPUI's API. Each one is off or neutral by default: an interface that does not use it draws and behaves exactly as before (the golden is unchanged), so they have no reference patch. `reference/verify-deviations.js` reads the `DEV-nnn` entries only.

### ADD-001: window drag areas have holes under interactive elements

- **Component.** Port only: `runtime/src/glaze/platform/CeramicWindowOperations.hx` (`hitRegions`), `Hitbox.hx` (`windowDragRole`), `Interactivity.hx`, `Div.hx` (`noWindowDrag`), `Window.hx` (`excludeFromWindowDrag`).
- **Before.** Every `WindowControlArea.Drag` hitbox was published to the native window as one draggable rectangle (`ceramic.Screen.setWindowHitRegions`). The operating system took the presses anywhere in it, so a button drawn in a title bar never got its click on native targets. The areas were also read from the list filled while painting, which a view reused from the cache does not fill: a title bar in a cached view lost its drag area on the frames that reused it.
- **Now.** After each drag area, in drawing order, the published list has a `NORMAL` region (the app receives the pointer) for every hitbox drawn above a drag area that must keep the presses: an element with a listener of the left button (`onClick`, `onMouseDown(Left, ...)`, `onMouseUp(Left, ...)`, `onAnyMouseDown`, `onAnyMouseUp`, their capture forms, `onDrag`), a hitbox that blocks the mouse (`occlude()`, `blockMouseExceptScroll()`), another window control area (`Close`, `Max`, `Min`: `ceramic.WindowHitKind` has no kind for them, so the app handles their clicks) and an element marked `noWindowDrag()`. Each region is clipped to the content mask of its hitbox, and only published where it touches a drag area drawn before it. The last matching region wins, so a drag area drawn above such an element is draggable again. Elements that only react to hover, the right button, scrolling, mouse moves or presses outside of them (`onMouseDownOut`) do not make a hole. The list is read from the hitboxes of the frame, so cached views keep their areas.
- **API.** `div().noWindowDrag()` for an element without a listener (a label that must not move the window); `window.excludeFromWindowDrag(hitbox)` for an element written by hand that registers its mouse listeners itself (`window.onMouseEvent`).
- **Default.** Nothing is published for a window without a drag area, as before. Web, mobile and headless targets ignore the regions.
- **Tests.** `WindowDragRegionsTest` (10 tests on the published list: a button, the listeners that count and those that do not, blocking elements, other control areas, drawing order, clipping, a drag area above a hole, a hitbox marked by hand, a view reused from the cache), `ComponentWindowTest.testNativeHitRegions` unchanged.

### ADD-002: letter spacing

- **Component.** Port only: `TextStyle.hx` and `TextStyleRefinement.hx` (`letterSpacing`), `StyledMacro.hx` (`letterSpacing(len)`, `trackingTighter()`, `trackingTight()`, `trackingNormal()`, `trackingWide()`, `trackingWider()`, `trackingWidest()`), `TextRun.hx` and `FontRun.hx` (`letterSpacing`, pixels), `LineLayoutCache.hx` (`withLetterSpacing`), `WindowTextSystem.hx`, `LineWrapper.hx` and `TextSystem.hx` (`lineWrapper(font, fontSize, letterSpacing)`), `TextLayout.hx`, `StyledText.hx`.
- **What it does.** CSS `letter-spacing`: a length (pixels, rems, or `relative(em)` of the font size; negative to tighten) added after each character, the last one of the line included. Tailwind's `tracking-*` values are -0.05, -0.025, 0, 0.025, 0.05 and 0.1 em. The style is inherited like the other text style fields; `trackingNormal()` resets it.
- **How.** The style gives its runs a spacing in pixels (`TextStyle.toRun(len, remSize)`; text elements resolve rems and ems with the rem size of the window, like the font size). A font run keeps the spacing of its text run (runs of one font with different spacings are not merged). The spacing is part of the key of the line layout cache; on a miss with a spacing, the layout shaped by the platform text system is copied with its glyphs moved (`LineLayoutCache.withLetterSpacing`), never changed in place. The glyphs of one character (same byte index) move together. Everything that reads the layout follows: the width, `xForIndex`, `indexForX`, `closestIndexForX`, wrapping (`computeWrapBoundaries`), painting, underlines and backgrounds. The line wrappers used for truncation and by the kit's inline text are kept per font, size and spacing, and add the spacing to every character width.
- **Limits.** Kerning and ligatures are kept as shaped (CSS turns optional ligatures off with a letter spacing); a ligature counts as one character. `TextStyle.toRun(len)` without a rem size assumes 16 pixels for a spacing or a font size given in rems.
- **Default.** `null`: no existing path changes (the cache hash and key of runs without spacing are the same values, no copy is made, wrappers keep their widths).
- **Tests.** `LetterSpacingTest` (14 tests: width and glyph positions, negative spacing, the unspaced cached layout is untouched, spacing per run, glyphs of one character, index mapping, wrapping, wrapper widths, truncation, style fields and refinements, tracking methods, text elements: width, hit testing, inheritance, wrap, truncate, highlights).

### ADD-003: explicit grid track lists

- **Component.** Port only: `GridTrack.hx` (new), `GridTemplate.hx` (`tracks`, `ofTracks`), `StyledMacro.hx` (`gridTemplateCols([...])`, `gridTemplateRows([...])`), `Prelude.hx` (`fr`, `minmax`, `minContent`, `maxContent`), `TaffyLayoutEngine.hx` (`toGridRepeat`). The taffy port already computed these tracks: nothing changes there.
- **What it does.** CSS `grid-template-columns` and `grid-template-rows` with a list of tracks, where GPUI only has `repeat(n, minmax(_, 1fr))` (`gridCols(n)`). A track is a length in pixels or rems, a percentage (`relative(0.25)`), `fr(n)` (`minmax(auto, n fr)` like CSS), `auto()`, `minContent()`, `maxContent()` or `minmax(min, max)`. `colSpanFull()` and `rowSpanFull()` already existed.
- **Default.** A template without tracks converts as before. Templates compare by value, tracks included.
- **Not covered.** `repeat()` inside a list, `fit-content()`, named lines and areas. The kit's style inspector (`StyleJson`) writes and reads the `repeat` and `min_size` of a template only: an explicit list shows as a repeat of its number of tracks there.
- **Tests.** `GridTemplateTracksTest` (11 tests against sizes computed by hand from the CSS track sizing rules: `140px 1fr`, `1fr 2fr` with and without gap, `auto 1fr`, `6rem minmax(0, 1fr) max-content auto` at two rem sizes and with a gap, `min-content 25% 1fr`, `minmax` minimum and maximum, rows, `colSpanFull`, wrapping to new rows, the repeat form unchanged, equality).

### ADD-004: an element and its children drawn moved and scaled

- **Component.** Port only: `Transformation.hx` (moved out of `Svg.hx`: `withOrigin`, `fromMotion`, `intoElementMatrix`, `equals`), `TransformationMatrix.hx` (`inverse`, `isAxisAligned`, `mapBounds`), `Style.hx` and `StyleRefinement.hx` (`transformation`), `StyledMacro.hx` (`transformation(t)`), `Window.hx` (`withElementTransform`, `pushElementTransform`, `popElementTransform`, `currentElementTransform`, `windowMousePosition`, the transformed forms of the eleven paint functions), `TextPainter.hx`, `Path.hx` (`transformed`), `Hitbox.hx` (`transform`), `Interactivity.hx`, `ViewElement.hx` (cache key), `platform/CeramicWindowOperations.hx`, `scene/Scene.hx` (the fix below).
- **What it does.** CSS `transform` restricted to translation and scale: `div().transformation(Transformation.scaled(size(1.02, 1.02)))` draws the element and its whole subtree (shadows, background, border, text, images, icons, paths, children) transformed around a pivot relative to its bounds (`withOrigin(0.5, 0.5)`, the center, by default). The layout, the bounds of the elements and the scroll offsets do not change. Corner radii, border widths, shadow blurs and offsets and underline thicknesses follow the scale. Nested transformations compose, the parent's applying after the child's. It can be animated with `withAnimation`, and `Transformation.fromMotion(motionTransform)` takes the kit's `MotionTransform`. `window.withElementTransform(matrix, f)` is the same for an element written by hand (a matrix in logical pixels), with the form of `withElementOpacity`.
- **How.** Applied when each primitive is emitted: the scene, the shaders, the renderer and the damage tracking are unchanged. While a transformation is active the paint functions map their arguments and call themselves with the transformation off, so the path without transformation only gains one test of a flag. Content masks stay upright rectangles: when a transformation is pushed, the current mask is brought into the inner coordinates, the masks pushed inside intersect it there, and a primitive is emitted with the current mask mapped back. Text is rasterized at the scaled size in quarter steps (1, 1.25, 1.5...) and the sprite is stretched for the rest, so an animated scale does not rasterize every glyph on every frame and a small pulse reuses the glyphs of the text at rest; a translation alone keeps the usual glyph path. An icon keeps its tile and gets the transformation in its sprite matrix (no raster per frame). Paths are painted from a transformed copy.
- **Mouse.** A hitbox inserted inside a transformation records it (`Hitbox.transform`; its `bounds` and content mask stay in the coordinates of the element) and every hit test brings the mouse position back into those coordinates, so the element is hovered and clicked where it is drawn. A mouse listener registered inside a transformation is called with a copy of the event whose positions are in the coordinates of its element, and `window.mousePosition()` answers in them as well (also while the elements inside draw); `window.windowMousePosition()` is always in window coordinates. A text that can be selected or a scrollbar inside a scaled element therefore keep working. Drag regions and text input regions published to the platform follow the drawing.
- **View cache.** The transformation a view is prepainted and painted in is part of its cache key, like the opacity: a transformation that changes on every frame draws the views inside it again, not the others. A view rendered alone in place is drawn in the transformation it was drawn in.
- **Limits.** No rotation of an element: `transformation()` with a rotation ignores the rotation, and `withElementTransform` ignores a matrix with a rotation or a shear (an error is logged in debug builds). Rotating a subtree needs a matrix on every primitive, slanted clipping in the nine shaders and slanted hit areas; glyphs (ADD-005) and icons (`svg().withTransformation`) can be rotated. Deferred draws (popovers, menus, tooltips) do not follow the transformation, as they do not follow the opacity: they are anchored at the position without transformation. With two different scales, radii and blurs use their geometric mean. A negative scale mirrors positions, not the content of text and images. A transformation set by a hover style applies when painting only (GPUI computes hover styles in the paint phase): the hitbox keeps its place. A Ceramic visual (`visual()`) inside a scaled element is drawn scaled but receives pointer coordinates that are not brought back.
- **Fix made on the way (original defect).** A sprite with a transformation (an icon scaled or rotated with `svg().withTransformation`) was ordered and culled from its rectangle before the transformation (`Scene.assignOrder`, like GPUI's `Scene::insert_primitive`): scaled up near the edge of its content mask it could disappear, or be drawn under what it covers. The scene now uses the upright box around its transformed corners (`Scene.assignOrderTransformed`), which the renderer and the damage tracking already used to place it. Sprites without transformation take the same path as before. This can change the draw order of the scenes that hold a transformed icon (the spinner) when its box overlaps other primitives that its untransformed rectangle did not.
- **Default.** `null`: nothing is pushed, the flag is false, hitboxes and listeners have no transformation.
- **Tests.** `ElementTransformTest` (21 tests: matrix helpers, the transformation value, translation, scale around the center and a corner, children with radii and borders, nesting, content masks inside and outside, shadows, rotation ignored, `withElementTransform`, a zero scale, text at the scaled size and stretched, raster steps, text positions inside a scaled element, icons, the culling fix, a scaled button clicked where it is drawn with its hover, occlusion, drag regions, a view inside an animated transformation with the cache check on, a view rendered in place compared with a full frame).

### ADD-005: a glyph painted with a transformation

- **Component.** Port only: `Window.hx` (`paintGlyph(origin, fontId, glyphId, fontSize, color, ?transformation)`, `paintEmoji(origin, fontId, glyphId, fontSize, ?transformation)`), `TextPainter.hx` (`emitGlyphTransformed`, `emitEmojiTransformed`).
- **What it does.** The optional matrix (logical pixels) transforms the glyph around its origin on the baseline: translation, scale and rotation. The glyph is rasterized as usual and the matrix goes into its sprite (the matrix sprites already carry for icons), so nothing is rasterized per frame; a rotated glyph is slightly softened by the linear filtering of the atlas, like a rotating spinner icon. Inside an element transformation (ADD-004) both apply, the element's last.
- **Emoji.** Color sprites have no matrix (adding one means a change of the color sprite shader, the renderer and the damage tracking on every backend): the translation and the scale of the matrix are applied by moving and stretching the sprite around the glyph origin, a rotation is ignored.
- **Default.** Without the argument (or with the unit matrix) the sprite is the one painted before.
- **Tests.** `GlyphTransformationTest` (4 tests on the sprite fields: no transformation, translation, scale, a quarter turn and one degree around the origin, inside an element transformation, emoji moved and stretched with the rotation ignored).

### ADD-006: the delay of key sequences can be set

- **Component.** Port only: `App.hx` (`pendingInputTimeout()`, `setPendingInputTimeout(seconds)`), `Window.hx`.
- **What it does.** GPUI replays the keys of an unfinished key sequence after a constant second (`PENDING_INPUT_TIMEOUT`). `cx.setPendingInputTimeout(1.5)` changes it for the sequences that start or advance afterwards, in every window of the app.
- **Default.** 1 second, GPUI's value.
- **Tests.** `KeyDispatchWindowTest.testPendingInputTimeoutCanBeChanged`.

### ADD-007: window zoom

- **Component.** Port only: `Window.hx` (`setZoom(zoom)`, `zoom()`, `WindowOptions.zoom`, `screenToWindow`, `windowToScreen`), `GlazeInput.hx`, `TextInputBridge.hx`, `VisualElement.hx`, `platform/CeramicWindowOperations.hx`.
- **What it does.** The zoom of a web page: the scale factor of the window is the scale factor of the platform window (the density of the screen) times the zoom, and its viewport is its size on the screen divided by the zoom. The interface is laid out again in that viewport and everything is drawn at the new scale: text is rasterized at the new size (the glyph and icon tiles are keyed by the scale factor, like after a change of density), images, editors, popovers, menus and tooltips grow with the rest, since they are drawn by the window. The window keeps its size on the screen: the renderable keeps its size and presents the scene at the density of the screen.
- **How.** `_scaleFactor` and `_viewportSize` are derived from the platform scale and the size on the screen in two places (`applyPlatformScale`, `applyViewport`); with a zoom of 1 they are the same values as before, computed without any multiplication or division. The conversions between screen and window coordinates go through `Window.screenToWindow` and `windowToScreen` (mouse, touch, text input rectangle of the IME, window drag and resize regions, window menu, pointer events of `visual()` elements), which are the renderable's own conversions with a zoom of 1. Scroll distances given in pixels are divided by the zoom. A change of zoom calls the bounds observers, like a resize.
- **Default.** 1: no arithmetic changes.
- **Tests.** `WindowZoomTest` (5 tests: viewport and scale factor at several zooms, a window zoomed twice draws the same quads and the same glyph sprites and tiles as a window of half the size at twice the scale factor and comes back to the unzoomed drawing, resize and bounds observers and a change of platform scale under a zoom, mouse positions and a click, the regions given to the platform).

### ADD-008: rich text (`RichText`, and the rich text fields of the paragraph engine)

- **Component.** gpui-base's paragraph engine, used by the markdown view (`crates/base/src/text/inline_flow.rs`, `inline.rs`). Port: `runtime/src/glaze/kit/base/text/InlineHighlight.hx`, `InlineFlow.hx`, `InlineMotion.hx` (new: `InlineAnimation`, `InlineTextTransform`, `InlineMotion.transformText`, `InlineMotionFragment`), `runtime/src/glaze/kit/text/RichText.hx` (new: `RichText`, `RichSpan`, `RichTextStyle`, `RichTextAnimation`, `RichFontSize`, `RichLength`, `RichWhiteSpace`).
- **Behaviour of the original.** The engine mixes families, weights and sizes on one baseline, with rounded boxes, atomic inline objects, links and selection, but only as the markdown view needs it: a box is the inline code chip (deduced from the code font size scale, with fixed paddings and the theme's radius), only a span of another family is measured before wrapping, there is no letter spacing, case, alignment nor animation, and nothing exposes it as a component.
- **What it does.**
  - `InlineHighlight` gains nullable fields: `box` (a `StyleRefinement`: background, border, corner radii, paddings, horizontal margins; no implied padding, square corners unless the box rounds them), `fontSizeAbsolute`, `fontSizeRelative`, `letterSpacingPx`, `letterSpacingEm` (em of the span's own size), `textTransform`, `opacity`, `transformation`, `animation`.
  - `InlineFlow`: a boxed, transformed or animated span is a fragment of its own; a span with another size, a letter spacing, a box or a per character animation is measured before wrapping; a boxed span is never broken and the words of a span animated per character are never cut; `textAlign(align)` moves each line in the width of the flow (an aligned flow takes the width it wraps at); `preWrap(true)` lets the spaces that end a wrapped line hang past the width.
  - The case is applied when the text is built (`InlineMotion.transformText`, the same mapping on every target: ASCII, Latin-1, Latin Extended-A, basic Greek and Cyrillic, the sharp s becoming `SS`), so ranges are computed on the text shown.
  - A transformed or animated fragment is painted by `InlineMotionFragment` instead of the text leaf: it walks the glyphs of the shaped line and paints each one with its matrix (ADD-005), sampling `InlineAnimation` (keyframes of `MotionTransform`, a `Timing`, `perRun()` or `perCharacter(stagger, ahead)`, `translationInEm()`) at the time elapsed since the flow first painted an animated span. A run animated as a whole moves with its box under an element transformation (ADD-004: translation and scale; a rotation of a whole run is left out); a per character animation turns and moves each glyph around the center of its cell and leaves the box and the decorations still. Underlines and strikethroughs follow a run animated as a whole and stay still under characters animated one by one. The fragment asks for the next frame only while it is inside the content mask and its animation runs, and paints the resting text under reduced motion. It takes no part in selection and its links are not clickable.
  - The animation descriptor is not part of `InlineHighlight.equals` (only whether there is one, and whether it is per character), so the layout key of a flow does not change with it: a frame of an animation lays nothing out.
  - `RichText.component(id).spans([...]).whiteSpace(...).textAlign(...).onLinkClick(...)` builds the items of a flow from `RichSpan.text`, `box`, `element` and `lineBreak`, with `RichTextStyle` values (`merge` layers two styles).
- **Default.** Every new field is null, every new option off: a highlight without them goes through gpui-kit's arithmetic unchanged (the code chip keeps its insets, bounds and radius; two adjacent code spans still make one fragment), and nothing in the markdown view sets them.
- **Scope.** None in the golden. The gallery page "Rich Text" is added to the pages of the port (`Gallery.portStories`), after the gpui-kit pages.
- **Tests.** `RichTextTest` (20 tests): sizes on one baseline, the bounds of a box with padding, border and margin, a box kept whole, letter spacing in pixels and em and its width, spaced and bigger spans wrapping, case with a length change and the ranges that follow, white space rules, hanging spaces, alignment, a word animated per character kept whole, no layout while animating (`FLOW_LAYOUTS`), one transform for a whole run, a new descriptor of the same shape keeping the layout, a finite animation that stops asking for frames, reduced motion, a fixed transformation leaving the line alone, a highlight without rich fields unchanged, a box moving with its animated run, a paragraph with an inline element laid out every frame (the engine's rule), the gallery page drawing and animating. The ported gpui-kit text tests pass untouched.

### ADD-009: a view can record what it depends on

- **Component.** Port only: `Window.hx` (`recordViewDependency`), over the existing `ViewDependencies` (the shared scroll handles of ENG-001).
- **What it does.** `window.recordViewDependency(state, () -> changed)` is called while a view renders, prepaints or paints. When the next frame starts, a view whose check answers true renders like a notified view instead of being reused from the cache. For what no entity notifies: the focus, a setting read through a plain reference. It never asks for a frame.
- **Cache check.** With `glaze_verify_cache`, a frame during which the focus moved while it was being drawn (a render that focuses a handle: the refresh asked is ignored, GPUI's rule) is not reported; a view that stays stale is reported by the next frame.
- **Default.** Nothing recorded: nothing changes.
- **Tests.** Cityscape `StaleEditorCacheTest` (the editor's paint view records its focus and its layout).

### ADD-010: a persistent component can render for a prop that is not observable

- **Component.** Port only: `Component.hx` (`propsApplied`), `Window.useComponent`.
- **What it does.** `function propsApplied():Bool` is called on a persistent component each time its parent renders it again, after the props were assigned. Returning true renders the component in that frame. A component that compares a `@prop(unobserved)` by content says there whether it really changed, so a parent can build the same value again at each render without rendering the component, and a real change is not left for a later render.
- **Default.** Returns false: unobserved props are applied at the component's next render, as before.
- **Tests.** Cityscape `StaleEditorCacheTest` (font size and wrapping through the `options` prop of the editor), `EditorOptionsPropTest`.

### ADD-011: every unfinished key sequence can time out

- **Component.** Port only: `App.hx` (`pendingInputAlwaysTimesOut()`, `setPendingInputAlwaysTimesOut(always)`), `Window.hx`.
- **What it does.** GPUI starts the countdown of a pending key sequence only when the keys typed so far have a binding of their own, or when a text input would take the key as text. A prefix that only starts longer sequences waits without limit. With `cx.setPendingInputAlwaysTimesOut(true)` it also times out after `pendingInputTimeout()`: the keys are replayed and the sequence is forgotten.
- **Default.** False: GPUI's rule.
- **Tests.** `KeyDispatchWindowTest.testAPrefixWithoutABindingWaitsWithoutLimitByDefault`, `testAPrefixWithoutABindingTimesOutWhenAsked`.

### ADD-012: Hide, Hide Others and Show All menu items

- **Component.** Port only: `Menu.hx` (`OsAction.Hide`, `HideOthers`, `ShowAll`), `platform/CeramicPlatformOperations.hx`; Ceramic `ceramic.MenuItemRole` (`HIDE`, `HIDE_OTHERS`, `SHOW_ALL`); clay `linc_sdl_menu_mac.mm`, `MenuItemSpec`.
- **What it does.** `MenuItemTools.osAction('Hide My App', action, Hide)` gives the item the system's behaviour on macOS: the native item sends `hide:`, `hideOtherApplications:` or `unhideAllApplications:` to the application object, so the system does it and the action is not dispatched. Without a binding of the action, Hide shows `cmd-h` and Hide Others `alt-cmd-h`. On the other platforms, and in the kit's popup of the app menus, they are regular items: the action is dispatched.
- **Default.** GPUI's six roles are unchanged.
- **Tests.** `AppMenuBarTest.testHideRolesOfTheApplicationMenu` (roles, default shortcuts, a binding winning). The native part was checked for syntax only (`clang -fsyntax-only`), not run.

### ADD-013: selection in a standalone `RichText`

- **Component.** gpui-base's text selection of the markdown view (`crates/base/src/text/state.rs`, `text_view.rs`, `selection_adapter.rs`, `inline.rs`). Port: `runtime/src/glaze/kit/base/text/TextViewState.hx`, `InlineSelectionScope.hx` (new), `InlineFlowSelection.hx` (new), `runtime/src/glaze/kit/text/RichText.hx`.
- **Behaviour of the original.** Text is selectable inside a `TextView` only: the text leaves read the state of the view while it prepaints and paints, and the copied text comes from a walk of the parsed document.
- **What it does.** `RichText.selectable(true)` wraps the paragraph in an `InlineSelectionScope`, which does for one `InlineFlow` the selectable half of the `TextView` element: a `TextViewState` made by `TextViewState.singleFlow` (no document, `selectable` on) is on the state stack while the paragraph prepaints and paints, its selection adapter registers with the window selection layer, and the container takes the focus handle, the `TextView` key context and the copy and select all actions. Nothing of the selection is written twice: drag, shift click, multi clicks, touch handles, auto focus and clipboard are the code of the markdown view. `TextViewState` gains `flowSelection` (null for every text view): when set, `selectedTextIn` reads the selected text from the item states of the flow (`InlineFlowSelection`, the counterpart of `Paragraph.selectedText`), `resetSelection` clears them, and `flowTextChanged` drops a selection whose text changed. The body of the prepaint closure of `TextViewState.render` moved, unchanged, to `TextViewState.contentPrepainted`, which the scope calls too.
- **Default.** `selectable` is false: the `RichText` renders the same elements as before. A `TextView` never has a `flowSelection`, so its paths are the ones of gpui-kit.
- **Limits.** A transformed or animated span is painted by `InlineMotionFragment` (ADD-008), not by the text leaf: it shows no selection, no selection starts in it, and its text is copied only when the selection covers text on both sides of it in the same text item. Inline elements (`RichSpan.element`) are not copied. Inside a selectable `TextView` the scope steps aside and the view selects the paragraph. The selection needs the kit's `Root`, as for `TextView`.
- **Scope.** None in the golden (no scene has a selectable `RichText`).
- **Tests.** `RichTextSelectionTest` (16 tests); the ported selection tests (`TextWindowSelectionTest`, `TextViewTest`, `TextSelectionTest`, `BaseTextSelectionTest`, `TextInlineTest`, `TextViewStateTest`) are untouched.

### ADD-014: variable fonts and the system font of macOS

- **Component.** Port only: `platform/CeramicTextSystem.hx` (`variableFonts`, `variableFontTracking`,
  `variationId`, `sizedFace`), `platform/SystemFontFamilies.hx` (`aliasFamily`, `appleFamilyAliases`),
  on top of `ttf.Font.instance()`.
- **What it does.** A face with a `wght` axis gives every font weight through an instance (one font
  id per weight), italic through the italic file of its family or its `ital` / `slnt` axis, a face with
  an `opsz` axis is shaped and rasterized with the instance of the font size, and the `trak` tracking
  of a variable face is added to its advances. With system families, `system-ui`, `-apple-system`,
  `BlinkMacSystemFont` and `.AppleSystemUIFont` are the system font of macOS and `ui-monospace` is
  SF Mono, like in Safari (Chromium does not know that name and falls through to the next family).
- **Default.** Static fonts are not concerned; `.SystemUIFont` and the substitutes of well known names
  are unchanged; nothing applies without system families unless a variable font file is added.
- **Tracking between two sizes of the table.** The value is interpolated, then truncated toward
  zero to a whole font unit, as CoreText does, and WebKit with it (-49 at 16.8 px where the
  interpolation gives -49.6, -26 at 14.45 px for -26.5, +6 at 11.45 px for 6.6). HarfBuzz and
  Chromium round half up instead (measured on Chromium 130: -50 at 16.8 px), so a Chromium view is
  up to one font unit per glyph narrower.
- **Scope.** None in the golden (no variable font, no system families).
- **Tests.** `VariableFontTest` (9 tests), `ttf` `VariationTests` against fontTools.

### ADD-015: the measured width of a text can stop at a device pixel

- **Component.** Port only: `runtime/src/glaze/TextWidthSnap.hx`, `Window.textWidthSnap`, `TextLayout.hx`.
- **Behaviour of GPUI.** The measured width of a text is rounded up to a whole logical pixel
  (`elements/text.rs:772`, `size.width.max(line_size.width).ceil()`), then every measured leaf is
  rounded up to a device pixel (`taffy.rs:273` and `423`), line heights are snapped to a device pixel
  (`elements/text.rs:643`, `window.pixel_snap`) and box edges are rounded to device pixels after layout
  (`taffy.rs`, `layout_bounds`). The port does the same (`TextLayout.hx`, `TaffyLayoutEngine.hx`).
- **What it does.** `window.textWidthSnap = TextWidthSnap.DevicePixel` leaves the first rounding out:
  the box of a text is rounded up to a device pixel only (half a logical pixel at a scale factor of
  2). It is still at least as wide as its text and a whole number of device pixels wide, so the
  rounding of its edges cannot make it narrower than the text (no wrap or truncation appears).
- **Default.** `WholePixel`: GPUI's rule. At a scale factor of 1 the two values give the same sizes.
- **Scope.** None unless set. Not concerned in either mode: line heights, the kit's rich text
  (`InlineFlow` never rounded its fragments to whole pixels), text inputs.
- **Tests.** `TextElementTest.testTextWidthSnap`.

### ADD-016: an animation frame that renders only the animated view

- **Component.** Port only: `Window.hx` (`requestAnimationFrameInPlace`), used by the kit's `InlineMotion.hx` (the animated spans of `RichText`, ADD-008).
- **Behaviour of GPUI.** `window.request_animation_frame()` notifies the current view on the next frame, and the port draws that view with its ancestors (`animationViews`, see `Window.renderInPlace`): code written for GPUI often animates a parent from what an animated child does.
- **What it does.** `window.requestAnimationFrameInPlace()` notifies the current view on the next frame like `cx.notify()`: when the view can render alone (in place rendering, the rules of `renderInPlace`), its ancestors come from the cache; otherwise the whole frame is drawn as for any notified view. It is for animations that change only what the view paints. A view that asks for both kinds in one frame is drawn with its ancestors. The frames drawn are the same as with `requestAnimationFrame` (checked by `glaze_verify_cache`, which compares each frame drawn in place with a full frame).
- **Kit.** An animated span of `RichText` changes only its paint (it never lays the paragraph out again), so `InlineMotionFragment.paint` asks for its frames this way: the view the paragraph is drawn in renders alone at each frame of the animation, not the window around it. For this to apply, the paragraph must be in a view or persistent component of its own, laid out by a flex or grid parent (a block parent cannot be laid out again alone).
- **Default.** `requestAnimationFrame` is unchanged. The only change of behaviour is in the kit: the ancestors of the view drawing an animated `RichText` span no longer render on each of its frames.
- **Tests.** `InPlaceRenderingTest.testAViewAnimatedInPlaceRendersAlone`, `testBothAnimationFramesDrawTheAncestors`, `RichTextTest.testAnAnimatedSpanRendersOnlyItsView`.

### ADD-017: Minimize, Zoom and Full Screen menu items

- **Component.** Port only: `Menu.hx` (`OsAction.Minimize`, `Zoom`, `ToggleFullScreen`), `platform/CeramicPlatformOperations.hx`; Ceramic `ceramic.MenuItemRole` (`MINIMIZE`, `ZOOM`, `TOGGLE_FULL_SCREEN`); clay `linc_sdl_menu_mac.mm`, `MenuItemSpec`.
- **What it does.** Like ADD-012 for the Window menu: on macOS the native item sends `performMiniaturize:`, `performZoom:` or `toggleFullScreen:` along the responder chain to the key window, so the system does it and the action is not dispatched. AppKit titles the full screen item Enter Full Screen or Exit Full Screen and adds no full screen item of its own. Without a binding of the action, Minimize shows `cmd-m` and Full Screen `ctrl-cmd-f`. On the other platforms, and in the kit's popup of the app menus, they are regular items: the action is dispatched.
- **Default.** The roles are only used when a menu asks for them.
- **Tests.** `AppMenuBarTest.testWindowRolesOfTheWindowMenu` (roles, default shortcuts). The native part is checked by the native build of the suite.

### ADD-018: a window in an OS window of its own

- **Component.** Port only: `Window.hx` (`WindowOptions.nativeWindow`, `ceramicWindow`, `platformWindow`; `Window.platformWindow`, `hasPlatformWindow`, `platformWindowResized`, `platformWindowMoved`, `platformWindowActiveChanged`, `platformWindowCloseRequested`, `platformWindowClosed`, `onWindowShouldClose`, `requestClose`, `bounds`, `setBounds`, `displayBounds`, `setWindowTitle`, `windowTitle`, `showWindow`, `hideWindow`, `isWindowVisible`, `isMinimized`, `restoreWindow`, the activation stack), `PlatformWindow.hx`, `NativeWindowOptions.hx`, `PlatformDisplay.hx`, `platform/CeramicPlatformWindow.hx`, `platform/CeramicWindowOperations.hx`, `platform/SceneRenderable.hx` (`presentExternally`), `GlazeInput.hx` (`windowMouseDown`, `windowMouseUp`, `windowMouseMove`, `windowMouseScroll`, `windowMouseLeave`, `windowActiveChanged`, `keyWindow`, `receivesKeys`), `TextInputBridge.hx` (`session`, `keyWindowChanged`), `VisualElement.hx` (`mountFilter`), `App.hx` (`windows`, `windowStack`, `supportsNativeWindows`, `displays`, `primaryDisplay`, `onWindowClosed`, `onLastWindowClosed`), `PlatformOperations.hx` (`displays`), `Glaze.hx`. Ceramic: `ceramic.Window`, `app.createWindow`.
- **What it does.** In GPUI every window is an OS window (`Window` over its `PlatformWindow`). The port left that split out: a Glaze window is a Ceramic renderable shown in the Ceramic screen, and several of them share the app window. With `WindowOptions.nativeWindow` (a `NativeWindowOptions`: title, size, position, minimum size, resizable, borderless, borderless shadow, title bar style and traffic light position on macOS, hidden, utility, always on top, focusable, transparent, parent window), `Window.open` creates an OS window for the Glaze window; `WindowOptions.ceramicWindow` shows it in an existing `ceramic.Window` it does not own. The window then has a `PlatformWindow` (`glaze.platform.CeramicPlatformWindow` on a `ceramic.Window`), which it follows like a GPUI window follows its platform window: size and scale factor (`on_resize`), position (`on_moved`), keyboard focus (`on_active_status_change`), close requests (`on_should_close`), mouse events (`on_input`). Tests give a window a platform window of their own (`WindowOptions.platformWindow`).
- **How.**
  - Rendering: the render texture of the window is given to the `ceramic.Window` as its `content`, which Ceramic draws to the OS window as it is, with no copy. The renderable is mounted in that texture (`SceneRenderable.presentExternally`), without the quad that shows the texture in the screen, and the scene is drawn with the rows of a regular Ceramic render texture (no mirror). A window that is not rendered to a texture has its renderable mounted in the `ceramic.Window`.
  - Input: the mouse events of the OS window go to its Glaze window, in the coordinates of the window. A press keeps its window until the release, the mouse leaving the OS window ends the hover, the cursor is the one of the hovered window. Keys and text go to the window whose OS window has the keyboard focus (`GlazeInput.keyWindow`), or to the active window of the screen when the app window has it. Ceramic's text editing, which is one for the app, runs for the window that receives the keys and moves with the focus (`TextInputBridge.keyWindowChanged`).
  - Operations: `CeramicWindowOperations` acts on the OS window of the window (activate, minimize, zoom, window menu, title bar double click), `Window.isFullscreen`, `toggleFullscreen` and `resize` too, and the drag and resize regions of the window are given to its own OS window (one owner per OS window; the windows of the screen still share the app window).
  - `visual()` elements: the filter that renders the hosted visual is mounted in the texture the OS window shows (it follows a new texture when the window is resized), and its hit visual is a child of the renderable, so Ceramic gives the hosted visual the pointer events of that OS window only.
  - Closing: a close request of the system asks the `onWindowShouldClose` callback (Rust `on_window_should_close`) and removes the window when it allows it. Closing the Glaze window closes its OS window, unless it was bound to an existing one. An OS window closed by someone else closes its Glaze window.
  - App: `cx.windows()`, `cx.windowStack()` (ordered by activation: a window comes first when it becomes active, which for an OS window is when the system gives it the focus), `cx.activeWindow()` (the first active window of the stack), `cx.displays()`, `cx.onWindowClosed` (Rust `on_window_closed`) and `cx.onLastWindowClosed` (port addition: the app decides whether it quits).
- **Default.** Off: without `nativeWindow`, `ceramicWindow` or `platformWindow`, a window is shown in the Ceramic screen as before and nothing of the above runs for it. `cx.activeWindow()` answers as before as long as no window is deactivated then activated again while another one is active: it used to answer with the active window opened last, it now answers with the active window activated last. Where the app cannot open OS windows (mobile, a browser, headless: `cx.supportsNativeWindows()` is false), `Window.open` with `nativeWindow` throws before anything is created.
- **Limits.** Touch events only exist on the screen. The cursor shape of a window in an Electron child window is not shown (Ceramic's web backend sets it on the main canvas). `ceramic.Visual.window` of a visual hosted by `visual()` is null when the window is rendered to a texture (the visual is in the texture the OS window shows, not in the `ceramic.Window` itself). A drag started in a window stays in that window: it gets its moves and its release from the system, drops on another window are not handled.
- **Tests.** `PlatformWindowTest` (17 tests with a fake platform window: opening where no OS window can be opened, size and scale factor taken from the platform window, resize, scale factor change and move, operations, hit regions per OS window, the window stack following the focus, the close request refused then allowed, a window without listener, a platform window that is gone, mouse events, keys, the text input session, a drag, the texture the renderable is mounted in). The real OS windows are checked by a two-window app run natively on macOS (ANGLE and core OpenGL) and in Electron at scale 1 and 2.

### ADD-019: each window lays text out at its own scale factor

- **Component.** Port only: `TextSystem.hx` (`useLayoutScaleFactor`, `layoutDependsOnScaleFactor`, line wrappers kept per scale), `WindowTextSystem.hx` (`setLayoutScaleFactor`, `useLayoutScaleFactor`, `layoutScaleFactor`), `LineLayoutCache.hx` (`invalidate`), `platform/CeramicTextSystem.hx` (`canvasLayoutScale`), `Window.hx`.
- **Before.** The text system of the app had one layout scale factor (`TextSystem.setLayoutScaleFactor`, for the Canvas fallback of the web, which measures at the device font size), set by each window when it was created and when its scale factor changed. Each change invalidated the line layouts of every window. Two windows of different scale factors (an OS window on another display, a window with a zoom, a fixed scale factor) therefore fought over it: the one that set it last decided how the other measured its fallback glyphs, and each change made both lay their text out again.
- **Now.** The scale belongs to the window (`WindowTextSystem.layoutScaleFactor`). A window makes its scale the one in use before it draws, before it dispatches an event and in every method of its text system that lays out text (`TextSystem.useLayoutScaleFactor`: a comparison when the scale is already the one in use, which is always the case with one window or windows of the same scale factor). Switching invalidates nothing: the line layouts are cached per window already, and the line wrappers, which keep the widths they measured, are kept per scale. A window whose scale factor changes invalidates its own line layouts only (`LineLayoutCache.invalidate`). Glyphs were already rasterized per window, at the scale factor of the painter of that window.
- **Default.** One window, or windows of one scale factor: the same layouts as before. `TextSystem.setLayoutScaleFactor` keeps its meaning (one scale for everything, invalidating the layouts) for code that lays out text without a window; windows no longer call it. `TextSystem.fontGeneration` no longer changes when a window changes scale factor.
- **Tests.** `PlatformWindowTest.testTwoWindowsOfDifferentScaleFactorsLayOutTextInTheSameFrame` (two windows at scale factors 1 and 2 with a Canvas fallback whose advances depend on the device font size: each one measures its fallback glyph at its own scale, drawn in both orders in the same frame, through `shapeLine`, a line wrapper and an event; neither invalidates the other; the glyph sprites of the second are twice as large; a window that changes scale factor lays out again alone), `testOneWindowKeepsTheFastPath` (windows of the same scale factor never switch the scale of the text system), `CanvasFallbackTest.testTextSystemLayoutScaleFactorInvalidatesLayouts` unchanged.

### ADD-020: the scope of a window

- **Component.** Port only: `Window.hx` (`Window.setScope`, `inScope`; `draw`, `dispatchEvent`, `dispatchAction`, `defer`, `runNextFrameCallbacks`, `destroy`, `observe`, `subscribe`, the bounds observers, `platformWindowActiveChanged`, `platformWindowCloseRequested`), `TextInputBridge.hx`.
- **Why.** In GPUI the code of a window gets its window as an argument (`window`, `cx`), and an app that has one state for each window reaches it from there. An app that keeps an ambient "current window" for code written without that argument (a global accessor read by many files) has no place to set it: the port calls a window from several entry points (a frame, an event of the system, text from the IME, a menu action, the callbacks a window deferred), and none of them is told to the app.
- **What it does.** `Window.setScope(enter, leave)` registers one pair of callbacks for the app. `enter(window)` is called before a window draws, dispatches an event or an action, runs its next frame callbacks and the callbacks it deferred (`window.defer`), calls its bounds observers, gets text from the system (`TextInputBridge`), is told that its OS window got or lost the focus or is asked to close, calls an observer or a subscriber registered through it (`window.observe`, `window.subscribe`), and is destroyed. `leave(window, token)` is called afterwards with what `enter` returned, also when the code in between throws. The calls nest (a window may draw while another one dispatches an event): `leave` restores what `enter` replaced. `window.inScope(f)` runs `f` the same way, for code of a window that is started from outside of it (a timer, a callback of the system).
- **Not covered.** What an entity does from a task or a timer of its own (`cx.spawn`, the executors), and the observers and subscribers registered on the app context (`cx.observe`, `cx.subscribe`): they are not the code of a window. An app subscribes through the window (`window.subscribe`) when what it does is for that window.
- **Default.** Off: without a pair, nothing is called and the entry points run as before (one null check each).
- **Tests.** `PlatformWindowTest.testTheScopeOfAWindowIsEnteredAroundWhatItRuns` (a draw, a draw nested in a deferred callback of another window, an event, a deferred callback, a next frame callback, `inScope`, a throw, no call without a pair). Used by Ceramic Editor to make the project of a window the current one (`editor.Workspace`).

### ADD-021: a drag that leaves its window

- **Component.** Port only: `WindowDrag.hx` (new), `PlatformDesktop.hx` (new), `WindowLeavingDrag.hx` (new), `platform/CeramicPlatformDesktop.hx` (new), `AnyDrag.hx`, `App.hx` (`platformDesktop`), `Interactivity.hx` and `Div.hx` (`dragAcrossWindows`), `GlazeInput.hx`, `NativeWindowOptions.hx` (`ignoresMouse`), `platform/CeramicPlatformWindow.hx`. Under it: `ceramic.Window.desktopScale` and `setIgnoresMouse`, clay `windowDesktopScaleOf` and `setWindowIgnoresMouseOf`, the launcher's `setChildWindowIgnoresMouse`; the launcher's `childWindowAtPoint` skips the tool windows that never take the keyboard only (it skipped every window that does not take it), as native builds do.
- **Why.** In GPUI a drag started by an element stays in its window: the window the button went down in gets the moves and the release, and nothing tells another window of the app that the pointer is over it (a drag between windows is the drag and drop of the system, with other events). An interface whose panels live in several OS windows drags a tab from a window to another, and out of every window.
- **What it does.** A drag may leave its window when its element says so (`.onDrag(...).dragAcrossWindows()`) or when the dragged value is a `WindowLeavingDrag` that says so. While such a drag is active, the moves and the release the system gives to the window the button went down in (the system keeps giving them to it while the button is down; `captureMouse` is asked for the platforms that need it) are handed to `WindowDrag` by the input bridge. The pointer is placed on the desktop (the position of the window plus the position in it, with `ceramic.Window.desktopScale` where the desktop counts in pixels), and the window of the app in front there is found (`App.platformDesktop`, a `PlatformDesktop`: `CeramicPlatformDesktop` on `ceramic.App.windowAtGlobalPoint`, and a fake desktop in tests).
  - Over another window of the app, that window is dispatched the same move at its own position: its `onDragMove` listeners and its drag over styles run, and it paints the view of the drag. The release is dispatched to it first, so the drop listener under the pointer takes the value, then to the window the drag started in.
  - The window the drag started in still gets every move and the release, at the real position of the pointer, which is outside of it; when another window covers it at the pointer, at the nearest position outside of it. It shows no hover for the drag there. A window the pointer leaves is told so (a move outside, then `MouseExitEvent`).
  - Over no window of the app, and over the frame of one (its title bar, outside of what it draws: that window still has the drag, and a release there is a release over it), the view is shown by a small OS window that follows the pointer (`PlatformDesktop.dragWindowOptions`: no frame, never focused, above the others, out of the task bar, transparent, ignoring the mouse where the platform can), opened the first time the pointer is there, hidden while it is over a window of the app, closed when the drag ends. It is placed where a window would paint the view (the pointer minus the offset of the pointer in the dragged element) and has the size the view was laid out at. `ceramic.App.windowAtGlobalPoint` never answers such a window.
  - Escape stops such a drag (`App.stopActiveDrag`): nothing is dropped, the window of the drag closes, and the key goes no further.
  - The OS window of the drag has the zoom of the window the drag started in (`Window.zoom()`): the view is as large as that window shows it, the OS window is the size of the view times the zoom, and the pointer is as far from its corner as in that window (`AnyDrag.cursorOffset` times the zoom). It lays out and paints the view in the scope of the window the drag started in (`Window.inScope`, ADD-020): the view was made there, and an application that keeps a current document per window finds the right one.
- **Default.** Off: a drag without the option behaves as before and asks the desktop nothing. Where the platform does not tell where the pointer and the windows are (`PlatformDesktop.supportsPositions()` false: Wayland, a browser, mobile, headless), a drag with the option stays in its window too.
- **Scope.** The Glaze windows of the Ceramic screen take part as the windows with an OS window do (the main OS window of an app is found by `windowAtGlobalPoint` as the others). Touch drags are not concerned. On native targets the window of the drag does not ignore the mouse: the system delivers the moves and the release to the window that has the button whatever is under the pointer (macOS and X11 by themselves, Windows with the capture), so it cannot take them; inside Electron it does (`setIgnoreMouseEvents`).
- **Tests.** `WindowDragTest` (fake platform windows on a fake desktop): a drag enters another window and is dropped there, each window hearing the moves in its own coordinates; the drag over styles and the view of the drag are shown by one window at a time; a window in front of the source gets the drag and the source is told a position outside; the OS window of the drag (place, size, following, hidden over a window, shown again, closed at the end, never opened when it cannot be); the title bar of a window; a drag stopped by `stopActiveDrag` and by Escape; a drag without the option, and a desktop that tells nothing; a dragged value that says it leaves its window; `testTheWindowOfADragHasTheZoomOfTheWindowItStartedIn`, `testTheWindowOfADragDrawsItsViewInTheScopeOfTheWindowItStartedIn`. On real windows: the drag sample of the dock on macOS and in Electron (see KIT-066).

### ADD-022: one window paints a drag, and the end of a drag is told

- **Component.** Port only: `AnyDrag.hx` (`sourceWindow`, `window`, `viewSize`, `dropped`, `cancelled`, `ended`, `endWindow`, `endPosition`, `desktopPosition`), `App.hx` (`onDragEnded`, `activeDrag` is a property), `Window.hx` (`draw`), `Interactivity.hx`.
- **Behaviour of GPUI.** The active drag belongs to the app, and every window that draws paints its view, at the last position the mouse had in that window: with several windows, a window that redraws while another one has the drag shows a second copy of the view. Nobody is told that a drag ended without a drop.
- **What it does.** A drag started by an element remembers the window it started in, and the window the pointer is over (the same one, unless the drag left it, ADD-021): only that window paints the view. A drag installed by hand (`cx.activeDrag = new AnyDrag(...)`, no window) is painted by every window, as in GPUI. `App.onDragEnded(callback)` is called when a drag is over, once the event that ended it was dispatched (so after the drop listeners): the `AnyDrag` says whether a drop listener was called (`dropped`), whether it was stopped (`cancelled`), the window the pointer was over and where (`endWindow`, `endPosition`), and where on the desktop for a drag that may leave its window.
- **Default.** With one window nothing changes. Nothing is called without a subscriber.
- **Tests.** `WindowDragTest.testADragWithoutTheOptionStaysInItsWindow` (a window that draws again while another has the drag does not paint it; the end is told), `testADragEntersAnotherWindowAndIsDroppedThere`, `testTheDragIsShownByAnOsWindowOverNoWindow`, `testAStoppedDragLeavesNothingBehind`; `PlatformWindowTest.testADragInAnOsWindowStartsMovesAndEnds` unchanged.

### ADD-023: an image that keeps its pixels when enlarged

- **Component.** Port only: `ImageRendering.hx` (new), `Img.hx` (`imageRendering`, `ImageStyle.rendering`), `Window.hx` (`paintImage`, one more optional argument), `scene/PolychromeSprite.hx` (`pixelSharpnessX`, `pixelSharpnessY`, `pixelSharpnessOf`), `platform/SceneRenderable.hx`, `platform/SceneDamage.hx`, `shaders/GlazePolySprite.hx` (`vertexParams` is a `Vec4`, `textureSize`).
- **Behaviour of GPUI.** Every image is sampled bilinear: a small pixel art image drawn larger than its pixels is blurred.
- **What it does.** `img(source).imageRendering(ImageRendering.Pixelated)`: an image drawn larger than its pixels on both axes, in device pixels, keeps them. It is the sharp bilinear of `ceramic.PixelArt` (`shaders.PixelArt`, `sharpen`): each point is read nearer to the middle of its pixel, so the bilinear filter of the texture only blends on the edge between two pixels, and every pixel has the same width at a scale that is not a whole number. The sharpness follows the scale, per axis: `scale - 1`, which gives an edge about one device pixel wide, and plain bilinear at a scale of 1. An image drawn at its size or smaller on either axis is drawn as `Smooth`. Rounded corners, opacity and grayscale are unchanged. A texture whose own filter is nearest stays nearest.
- **Default.** `ImageRendering.Smooth`: nothing changes for an image that does not ask (the sprite has a sharpness of 0 and the shader reads the texture where it did).
- **Scope.** `img()` only. The emoji of a text and `paintTexture` (`visual()`) are always smooth.
- **Tests.** `ImgTest.testAnImageIsDrawnSmoothUnlessAsked`, `testAPixelatedImageKeepsItsPixelsWhenEnlarged`, `testAPixelatedImageIsSmoothWhenReducedOnAnAxis`, `testThePixelSharpnessOfAScale`; `SceneDamageTest.testASpriteThatChangesHowItKeepsItsPixelsIsDamaged`. On real pixels: the Assets mode of the Ceramic editor, captured in Electron (WebGL).

## Decision policy

Decided by the owner on 2026-10-29:
- A defect of the original that is **proven by a render of the original** and has an **obvious fix** is fixed directly, as a new entry, without asking first.
- When the intent of the original is ambiguous (for example a value that has no effect and whose intended value is unknown), the owner decides before the fix.
- Every entry must be documented with **comparative captures**: crops of the affected region rendered by the original (pristine), by the patched original and by the port, side by side and zoomed, stored in `docs/deviations/DEV-nnn/` and shown in the entry, plus the numbers of the defect metric before and after.

The captures are built by `node reference/deviation-captures.js [DEV-nnn...]` from the `captures` of each declaration (scenario, device pixel region, zoom), nearest neighbour, with the columns always in this order and labelled: `ORIGINAL` (`test/golden/gpui-original/`), `PATCHED` (`test/golden/gpui/`), `PORT` (`test/golden/captured/`). A candidate uses `--spec reference/deviations/candidates/<name>.json`, whose captures name their own columns.

## Candidates awaiting a decision

Defects found in the original but not fixed yet. Each needs the owner's decision before becoming an entry (with proof, patch, declaration and port change).

- **GPUI `on_hover` keeps a single listener** (only a `debug_assert` guards it): a gpui-kit component Button with both `on_hover` and a tooltip silently loses its own `on_hover` in release builds (found by reading the code, reproduced by the port, no render proof yet).

- **gpui-kit editor with tab size 0 panics** (code reading only, no render proof yet): `crates/base/src/input/editor/indent.rs:138` iterates `(0..indent_count).step_by(tab_size.tab_size)`, and `step_by(0)` panics; `set_tab_size` accepts 0 (`indent.rs:510`) and indent guides are on by default for the code editor (`mode.rs:84`). The port throws at the same place. To prove with a scene when the code editor is ported (wave 11).
- **similar 2.7.0: diffs of two empty sequences panic in the utils** (proven by a reference run of the original crate, 16 recorded cases): the LCS diff of two empty sequences yields an empty `Delete` op, and `utils::diff_words`, `diff_chars` and the other helpers then panic with "slice out of bounds". The port throws the same error; gpui-kit is not affected (it uses Myers and `TextDiff` directly).
- **gpui-kit syntect backend scope rules** (code reading, proven by `HighlighterTest.testScopesMapByTheSyntectBackendRules`): in `semantic_name`, every `storage.type...` scope contains "type", so the `"type"` branch never runs (`int`, `bool` come out as keywords, against the code's own comment), and `is("meta")` is checked first, so the `meta.preprocessor`, `meta.function-call` and `meta.mapping.key` branches never run. Only visible with highlighting, which the reference has no truth for (the port's highlighter is an addition).
- **gpui-kit without tree-sitter: transparent diagnostic colors and ignored theme keys** (`wasm_stub.rs`): `StatusColors` returns transparent black, so diagnostics are invisible in syntect and wasm builds; the stub `HighlightThemeStyle` has no serde renames, so the dotted `editor.*` theme keys and `comment.doc` are ignored; the stub `SyntaxHighlighter::language()` returns an empty string. The port reproduces the reference build.
- **gpui-kit Accordion open indices come from a `HashSet`**: the list passed to `on_toggle_click` has a random order per process (the port keeps the opening order; the scenes sort it). Not a visible defect; the toggle reports themselves are fixed by DEV-008.
- **gpui-kit Stepper separator, vertical with `text_center`, uses `mx` instead of `my`** (`stepper/item.rs`), which also overrides its `ml` (code reading only).
- **gpui-kit ColorPicker::anchor() is never used** (code reading only).
- **gpui-kit Settings: no active item in the sidebar when the default selection is a group of a closed page** (minor UX): `default_selected_index` on such a group leaves the page item inactive and the group items hidden. Proof: `test/golden/gpui/kit-settings-small-light.png`.

## Checked, not deviations

The audit of the same defect class (two separately antialiased shapes sharing an edge) over every current scenario and the ported components (`runtime/src/glaze/kit`, `runtime/src/glaze/kit/base`):

- **GPUI core, `Div` with a background and a border of another color**: fixed by DEV-002 for rounded elements with a solid background and a solid, opaque border of one width. Left as in the original: dashed borders (`example-hello-world`, `borders`: the dash gaps show the background on purpose), borders of different widths per side (the red card of `div-decorations`), gradient backgrounds and translucent borders (see DEV-002).
- **Tags, outline badges, avatars without a status ring** (`Tag`, `Avatar`, `AvatarGroup`): background and border of the same or a close color, so the conflation only makes the edge a little more opaque (no foreign color). Not a defect.
- **Overlays of fills sharing a rounded corner** (progress fill over its track, nested rounded fills): no pair of quads with different bounds shares a rounded corner in the current scenarios.
- **Images with rounded corners** (`images`, `kit-avatars`): no image shares its edge with a quad below it (avatar images are inset by the border).
- **Focus rings** (`focus-ring`): drawn around the element with an offset, no shared edge.

### KIT-106: Tab, a tooltip anchored to the tab

- **Component.** `glaze.kit.tab.Tab` (`anchoredTooltip`), `glaze.kit.base.Tabs.BaseTab` (`wireAfterPress`), `TabGroupSkin`.
- **Behaviour of the original.** `Tab.tooltip` is the tooltip of a `Div`: placed under the pointer, without an arrow. The tabs of the dock used it for the tooltip the application gives (KIT-103), so it was the only tooltip of an application that did not point at its control.
- **Addition.** `anchoredTooltip(builder)`: the managed tooltip of the kit (`ManagedTooltip`), below the tab unless there is no room, with the arrow when the theme asks for one, hidden by a press until the pointer leaves. The tab holds one hover listener, so the one given by `onHover` is called after the one of the tooltip. `BaseTab.wireAfterPress` lets the tab add its listeners after the one that stops a press of the left button, since the last listener added is told first. The tabs of the dock now use it for the tooltip of KIT-103.
- **Default.** None: `Tab.tooltip` is unchanged, a tab without `anchoredTooltip` behaves as in the original.
- **Scope.** `Tab`, and the tabs of the dock that are given a tooltip.
- **Tests.** `KitTooltipAdditionsTest.testATabTakesATooltipAnchoredToItWithItsArrow`.
- **Upstream.** Not proposed.

### KIT-107: Tooltip, how near the edges of the window it goes

- **Component.** `glaze.kit.base.Tooltip.TooltipDefaults` (`withWindowMargin`, `windowMargin`), `TooltipPositioner`.
- **Behaviour of the original.** The element of a tooltip is kept 4 pixels from the edges of the window. The popup of the kit keeps a margin around what it draws (`theme.tooltipGap`, or 12 pixels), so what one sees stays that much further inside. Its arrow cannot leave the popup, nor stand on a rounded corner: next to a control near an edge of the window, it pointed beside the control.
- **Addition.** `TooltipDefaults.withWindowMargin(margin)`: the distance kept from the edges, which may be negative to take the margin of the popup away.
- **Default.** 4 pixels, as in the original.
- **Scope.** Every tooltip shown through `TooltipOverlay`.
- **Tests.** `KitTooltipAdditionsTest.testAnApplicationSetsHowNearTheEdgesATooltipGoes`.
- **Upstream.** Not proposed.

### KIT-108: Popover, the color of its ring

- **Component.** `glaze.kit.popover.Popover` (`ringColor`).
- **Behaviour of the original.** The hairline around the surface of a popover and around its arrow is the ring of the theme. A surface given another ground (a note, a warning) kept a gray hairline, and its arrow a gray outline.
- **Addition.** `Popover.ringColor(color)`: the hairline of the surface and the outline of the arrow are drawn in that color. The blurred shadow under the surface is unchanged.
- **Default.** Null: the ring of the theme, as in the original.
- **Scope.** A popover with its default appearance. Without it there is no hairline to color.
- **Tests.** `KitPopupLookAdditionsTest.testAPopoverTakesTheColorOfItsRing`.
- **Upstream.** Not proposed.

### KIT-109: ContextMenu, a menu without an item does not open

- **Component.** `glaze.kit.menu.ContextMenu` (`openMenu`).
- **Behaviour of the original.** A right click builds the menu and gives it the focus, whatever the builder put in it. A menu without an item draws nothing, but it is open all the same: it holds the focus, so the keys bound in the context of the element that had it (Escape, the arrows) no longer reach it, and nothing on screen tells why. An application whose builder answers an empty menu where a right click does something else (erasing in a canvas) lost its keys after each right click.
- **Change.** Once built, a menu that has no item is dropped: it is not opened, the focus stays where it was, and no dismissal is listened for.
- **Default.** This is the behaviour: a menu that would show nothing has no reason to open. A menu with at least one item, a separator included, opens as in the original.
- **Scope.** `ContextMenu` opened by a right click or a long press. A `PopupMenu` opened otherwise (a dropdown) is unchanged.
- **Tests.** `KitPopupLookAdditionsTest.testAContextMenuWithoutAnItemDoesNotOpenAndLeavesTheFocus`.
- **Upstream.** Not proposed.
