# Changelog

## 0.6.19

- **Cross-Alt Item Requests & Auto-Send Requested**:
  - Request items for your current character from **Global Search** (with exact stack amounts) and manage all requests in the shared **Requests** popup synced live with PadBag and PadBank.
  - Added **Send Requested** on both the **Inbox** and **Send Mail** tabs: automatically selects the requesting alt, splits exact stack sizes if needed (checking specialty/reagent bags and verifying enough free slots upfront), attaches the items, sends the mail, and removes fulfilled requests once delivery succeeds.
  - Added a bank-stock indicator on Inbox when requested items are sitting in your bank rather than bags, plus a one-time login reminder in chat.
- **Lightweight UI Animations (`Off / Subtle / Full`)**:
  - Added a new **UI Animations** setting in Settings (defaults to **Subtle**, zero idle CPU): smooth tab reveals, soft slot hover fades, gliding gamepad selection cursor, smooth progress bar, gentle request badge pulse, animated request popups, and smooth compose scrolling.
- **Send Mail Reliability & Gamepad Fixes**:
  - Properly excludes quest items (`bindType == 4`), conjured items, and damaged BoE gear from send plans, keeps random-suffix gear and caged battle pets distinct, and safely detaches pre-staged items before running Send Requested.
  - Hardened pending-send state with a 6 s timeout, localized mail-only `UI_ERROR_MESSAGE` filtering, attachment snapshotting on `MAIL_SEND_INFO_UPDATE`, same-realm name matching for optimistic alt mail, and gold-box blur before auto-send.
  - Fixed Inbox gamepad default focus (preferring mail rows over the Send Requested pill), live scale/theme/language sync, and expanded UTF-8 search folding.

## 0.6.18

- **Send Mail Gold / Silver / Copper Input & Postage Fixes**:
  - Kept `moneyCopper` in Lua state while editing (applying `SetSendMailMoney` / `SetSendMailCOD` right before `SendMail`, matching Blizzard's MailFrame) so manual typing never clamps mid-edit or double-counts staged money in postage calculations.
  - Added subtle `0` placeholders to empty unfocused coin boxes, auto-select on focus, `Shift+Tab` reverse cycling across Gold/Silver/Copper, red insufficient-funds highlighting, live refresh on `PLAYER_MONEY`, and clear error validation on submit.
  - Added `ClearAPIMoney()` cleanup on `MAIL_FAILED`, `UI_ERROR_MESSAGE`, `ResetState`, and `SendMail` pcall failures, and guarded `GetPostage()` against staged send-mail money.
- **Performance & Locale Improvements**:
  - Cached Send tab soulbound checks across bag scans, throttled gamepad checks and skipped unchanged frames in the cursor hover badge, unregistered `ADDON_LOADED` after init, and skipped unrenderable CJK locales on non-CJK clients.

## 0.6.17

- **Split-Pane Inline Mail Reader**:
  - Opening a mail now shows a side-by-side split-pane view inside the Inbox: the incoming mail list stays visible on the left (~44% width with a gold highlight bar on the active message) while the inline Mail Reader opens on the right (~55% width) with adaptive `6×2` (`8×2` for 13–16 items) attachment slots, scrollable body/invoice, and a 2-row `2×2` action footer (*Take Mail*, *Reply*, *Delete/Return*, *Close*).
  - Clicking or pressing `[A]` on another mail row switches the reader in-place; closing the reader restores the full-width Inbox list.
- **Inbox Summary Pill, Contact Filter Chips & Source Legend**:
  - Added a live Inbox Summary Pill showing mail count, total collectable gold, total attachment count, and protected C.O.D. count above the mail list.
  - Added 1-click contact filter chips (*All*, *Alts*, *Favs*, *Met*) on the *Send Mail* tab to filter the recipient dropdown immediately.
  - Added a unified `CornerTri.tga` Source Legend (Bags / Bank / Mail) to the *Search* tab filter bar.
- **Gamepad UX**:
  - Added **`L3` (`PADLSTICK`)** quick zone jump between the Inbox list and Split-Pane Reader, and between Left/Right panes on *Send*, *Contacts*, *Search*, and *Settings*.
  - Added **Right-Stick vertical (`PADRSTICKUP`/`PADRSTICKDOWN`)** body scrolling inside the Reader and page stepping across list/dropdown views.
  - Added horizontal row wrapping (`findRowWrap`) on D-Pad edges and skipped empty attachment slots, dimmed profession tiles, and `qPrev`/`qNext` buttons in gamepad navigation.
- **Performance, Memory/GC & Reliability Fixes**:
  - Shared a cached `Send:GetBagSnapshot()` across *Quick Attach*, *Send by Profession*, and `attachMatching` (eliminating 18 redundant full bag scans per refresh), fast-pathed `isBagItemBound` via `isBoundFlag` before tooltip scanning, hoisted `CountAttachments()` out of attachment loops, and clamped send gold after attaching items.
  - Debounced `MAIL_INBOX_UPDATE` snapshots via `queueInboxSnapshot()`, cached `GetContacts()`/`GetMetContacts()` with revision invalidation, capped optimistic alt mail entries at 50, reused scratch tables in `Engine:Scan()`/`FindNextAction()` and `Gamepad:CollectNodes()`, and fixed `doneCount` in slot-by-slot collection mode.
  - Replaced 18-strip corner triangle badges with 2-texture `Media/CornerTri.tga` badges, upgraded `realmIndexCache` to a 4-entry LRU, switched popup outside-click watchers to on-demand registration (removing accidental outside-click dismissal from `RuleEditor`), throttled `SyncBridge` polling, renamed local `Settings` to `SettingsUI` to stop shadowing `_G.Settings`, and guarded `GetWidth()`/`GetHeight()` fallbacks with `posDim` to fix first-open layout squishing (also flushing `LayoutPanes()` on every tab switch).

## 0.6.16

- **Contacts Tab & Notes**:
  - Added a dedicated **Contacts** side tab between *Send Mail* and *Global Search* for managing large per-realm contact lists with no 15-entry cap.
  - Supports searching by name, note, or profession, filtering (*All*, *Favs*, *Alts*, *Saved*), pagination (mouse wheel, arrows, and gamepad Right Stick), favoriting (star icon, right-click, or `[Y]`), manually adding contacts, editing a 60-character note on any contact (alts, saved, or recent), jumping straight to *Send Mail* (`[X]` on gamepad), and double-confirm deleting non-alt contacts (auto-detected alts remain protected with editable notes).
  - Saved contacts and notes persist per realm in `PadMailDB.contacts`, are preserved across *Reset defaults*, and display in the Send Mail `To:` dropdown and tooltips.
  - Localized all Contacts UI strings across all 11 supported languages.
- **Class, Level & Recently Met (Party/Raid) Finder**:
  - Characters now record class and level for your own alts (`PLAYER_LEVEL_UP` + login) and for players you group with in a party or raid (strictly event-driven via debounced `GROUP_ROSTER_UPDATE` and `PLAYER_ENTERING_WORLD`, never scanning mouseover, targets, or nameplates; combat-deferred and guarded against secret values and unknown levels).
  - Displays class color, localized class name, and level (`Lv. %d`) across the Contacts list, Selected Contact pane, hover tooltips, and Send Mail `To:` dropdown.
  - Added a **Met** filter pill inside the Contacts tab (per-realm capped at 100 entries in `PadMailDB.met`, preserved across *Reset defaults*) to search recently met party/raid players by name, class, level, or source (`Party`/`Raid`), save them to Contacts with one click (retaining class and level permanently), favorite them, jump straight to *Send Mail*, or remove them.
  - Supports WoW Forever two-word names and Retail/Classic cross-realm `Name-Realm` group members.
- **Narrower Single-Row Quick Attach Buttons**:
  - Converted Send Mail's Quick Attach buttons into compact themed icon tiles (`25×26`, `2px` gap, desaturated when disabled, gold hover border) with *Clear* pinned to the right edge so all 10 buttons (4 built-in + 5 custom + *Clear*) fit cleanly on a single row without widening or wrapping.

## 0.6.15

- **Grey Out Unavailable Buttons Across Inbox & Send Mail**:
  - Inbox Quick Collect buttons (*Take All*, *Money Only*, *Expiring*, *AH Mail*, *Clean Empty*) now desaturate their icons and grey out whenever their eligible count / gold total is `0` (tooltips remain available on hover).
  - Send Mail buttons (*Send Mail*, Quick Attach rules, *Clear*, Profession tiles, and Quick Gold buttons) now grey out whenever they have no matching items, no attachments/money to clear, no recipient/content to send, or insufficient gold.
  - Read `ns.VERSION` dynamically from `PadMail.toc` metadata.

## 0.6.14

- **Bottom Labeled Inbox Action Bar**:
  - Moved the 5 Inbox Quick Collect buttons (*Take All*, *Money Only*, *Expiring*, *AH Mail*, *Clean Empty*) from the top portrait strip to a full-width bar at the bottom directly above the status tray.
  - Upgraded each button to a 2-line labeled pill showing its icon and localized action name on top (all 11 locales) with the live item count / gold total (and confirm prompt when armed) below.

## 0.6.13

- **Fixed Native Right-Click Bag Attach (`SetSendMailShowing`)**:
  - `Send:SyncHiddenSendFrame` now calls WoW's `SetSendMailShowing(true/false)` (and `Send:OnMailClosed` resets `SetSendMailShowing(false)`), so WoW's client-side `UseContainerItem` recognizes Send Mail mode when PadMail's Send tab is open instead of trying to equip gear or consume scrolls/potions.
  - `PadMailAPI.IsSendTabOpen()` now verifies that PadMail's panel frame is actually shown, and `Send:AttachBagSlot` plays the warn sound and displays `ERR_MAIL_BOUND_ITEM` when attempting to attach a soulbound item.

## 0.6.12

- **Settings, Send Mail & Button Audit Fixes**:
  - Fixed Gold / Silver / Copper manual input creation (`makeEditBox(rightPane, 24, false)` instead of accidental multiline parchment `ScrollFrame`).
  - Fixed Send tab attachment slots to support Right-Click detach and Drag-and-Drop (`OnReceiveDrag`), clamped `moneyCopper` when toggling from C.O.D. back to Send Money, colored send validation errors in amber (`not ok`), and cleared coin EditBox focus on combat start.
  - Fixed live Inbox count refresh when changing `expiringDays`, `skipUnreadClean`, or clicking `Reset Defaults` (and re-scanned before arming `Clean Empty`), fixed Inbox row icon/tooltip lookup when attachment slot 1 was already looted, and fixed `pickerSelfWarn` missing name argument and Lockboxes self-mail validation.
  - Fixed Gamepad `[B]` escape from focused EditBoxes inside `OverridePicker` and `RuleEditor`, guarded Gamepad `HandleBagsClick` when `OpenBags()` returns `false`, fixed `qaCountText` and realm search slot theming/alpha, aligned `panelAlpha` default to `95`, exposed `PadMailAPI.GetAutoOpenBags` / `SetAutoOpenBags` for two-way sync with PadBag, and removed the unimplemented `Ctrl+F` hint from Search.

## 0.6.11

- **Fixed Auto-Open Bags at Mailbox with PadBag**:
  - Removed the `IsBagOpen(0)` fallback from `Compat.IsAnyBagOpen()` and added explicit `PadBagAPI.IsReplacing()` / `IsEnabled()` handling: when PadBag reparents Blizzard's bag frames into its hidden host (`PadBagHiddenBlizzHost`), Blizzard's `MailFrame` calling `OpenAllBags` made `IsBagOpen(0)` return `true` even though PadBag was closed, preventing `Auto-open bags at mailbox` from opening PadBag (and misaligning docking and Gamepad Bags focus).
  - Checked `ContainerFrameCombinedBags` and `ContainerFrame1..6` via `:IsVisible()` so PadMail also handles Blizzard UI fallback and third-party bag addons cleanly without false positives.

## 0.6.10

- **Manual Gold / Silver / Copper Input on Send Mail**:
  - Added three themed numeric input boxes (Gold, Silver, Copper with Tab navigation, Enter commit, and live sync with `+1g/+10g/+50g/-1g/0g`, C.O.D./Send mode, and player balance clamping) above the Quick Gold buttons on the Send tab so exact amounts can be typed directly.
- **Reliable Right-Click Bag Attach Sync**:
  - `Send:SyncHiddenSendFrame` now sets `MailFrame.selectedTab = 2` (`PanelTemplates_SetTab`) and suppresses mouse on `SendMailFrame` without hiding it, and `Send:AttachBagSlot` / batch attach target the first empty slot (`FindEmptySlot`) instead of risking slot-1 swaps; exposed `PadMailAPI.SyncSendFrame()` for PadBag.

## 0.6.9

- **Borderless Cutout Action Icons on Hover (Suite Parity with PadBag & PadBank)**:
  - Added crisp 64×64 transparent cutout icons (`Media/Actions/take.tga`, `money.tga`, `read.tga`, `detach.tga`) matching PadBag's unified style.
  - Hovering an **Inbox** row displays the matching borderless 26×26 cutout beside the pointer (loot pouch for item attachments, gold coins for money, envelope for letters/COD); hovering a **Reader** attachment or gold button shows Take/Money, and hovering a filled **Send Mail** attachment slot shows the leather satchel (Detach to bag), with guaranteed hide on leave, drag, tab switch, Reader close, gamepad mode, and window hide.

## 0.6.8

- **Themes, Transparent Chrome & Dark-Theme Readability**:
  - Replaced recursive NineSlice BFS with direct per-window chrome snapshotting so `Transparent` hides `Bg`, `TopTileStreaks`, `TitleBg`, and explicit center fills while preserving and tinting the 8 outer window border slices (restoring Classic parchment/grain/vignettes cleanly at the chosen opacity).
  - Updated `InsetFrameTemplate` panes to hide legacy template borders in non-classic themes and draw crisp 1px pixel-aligned borders with scaled translucent fills.
  - Fixed unreadable light-on-cream text in dark/transparent themes: `Reader` body box and `Send` multiline compose box now use themed `paperBg`/`paperBd` with theme-aware text color and gold (`#ffd966`) AH invoice labels (dark brown `#3a220a` in Classic), and `Reader` refreshes live on theme switch.
  - Added dark/transparent drop-shadowed cream ink in `Fonts.lua`, registered all previously hardcoded brown surfaces/popups/inputs/subtabs/pill buttons/route tiles/rules (`toMenu` and rule popups stay opaque `popBg`), and applied theme/opacity updates on startup, `ns.Set`, `ResetDefaults`, and standalone Settings creation.
- **Real Panel Opacity Slider & Settings Layout Fix**:
  - Replaced the stepper for **Panel opacity** with a real draggable, clickable, scroll-wheel, and gamepad-steppable `Slider` (15–100%, step 5%) and widened the **Theme** value pill (`100px`).
  - Standardized window height to `512px` and fixed the left Settings pane row height/pitch (`21px` rows at `23px` pitch with scaled checkboxes/arrows and a clean gap before the Appearance header) so rows no longer overlap (`380/390px`).
- **Companion API**:
  - Exposed `PadMailAPI.IsSendTabOpen()` so PadBag only displays the mail-attach cursor when the Send Mail tab is active.

## 0.6.7

- **Transparent Theme: More Robust NineSlice Handling**:
  - The window/pane NineSlice frame is now located recursively (children up to 3 levels deep, not only direct children/properties); non-classic themes hide the center fill of panes while keeping borders, with the whole-NineSlice fallback limited to Transparent.

## 0.6.6

- **Panel Opacity Slider & Transparent Border Fix**:
  - New **Panel opacity** setting (15–100%) exposes the existing `panelAlpha` value and scales pane/window alphas in every theme (previously clamped to a minimum of 50%/80%).
  - NineSlice center detection now also walks child frames and identifies the center fill by its opposite-corner anchors, so window/pane borders survive in the Transparent theme instead of the whole NineSlice disappearing.

## 0.6.5

- **Transparent Theme Fix (pane fills)**:
  - The previous fix only addressed the outer window frame. The inset panes have their **own opaque NineSlice center fill**, which kept the window looking solid in the Transparent theme. Transparent now hides the NineSlice center fill of every pane and window (identified by name or by large geometry, with a whole-NineSlice fallback), restoring it for Classic/Modern/Midnight.

## 0.6.4

- **Transparent Theme Is Transparent Now**:
  - The Transparent theme now also makes the outer window frame translucent: the opaque NineSlice center fill of the main window (and standalone settings window) is hidden in this theme so the world actually shows through, and the pane/row/slot/bar alphas are lowered (pane 0.48 → 0.30). Borders, portrait and close button remain; switching back to any other theme restores the fill.

## 0.6.3

- **Visual Themes (Settings → Theme)**:
  - Added four live-switchable themes shared across the Pad suite: **Classic** (parchment, default), **Modern** (flat dark slate), **Transparent** (semi-transparent dark glass), and **Midnight** (deep navy/violet). Switching repaints panes, rows, slots, bars and section ink instantly — no `/reload` needed; the left settings pane row pitch is tightened slightly (24→22px) to fit the new row.

## 0.6.2

- **Font Size Setting**:
  - Added **Settings → Font size (75–150%)**, an independent live text-size stepper so mail text can be enlarged without scaling the whole window (Panel scale still sizes frames); left settings pane row pitch tightened to fit the new row.
- **Blizzard UI Return Button Fix**:
  - The **PadMail** return button now sits inside the MailFrame title bar instead of floating above the window, and hides automatically when the Blizzard mailbox closes.
- Note: binding bag items to the action bar (Triangle/[Y]) remains a PadBag/PadBank feature — in PadMail's Send tab `[Y]` opens the recipient dropdown, and PadBag docks alongside the mailbox for `[L2]/[R2]` switching.

## 0.6.1

- **Quick Attach UI & Compatibility Fixes**:
  - Fixed the **Professions** / **Quick Attach** sub-tab buttons overlapping by 4 px on the 322 px wide Mail Routing pane.
  - Restored `pcall` + plain-frame fallback for `BackdropTemplate` on rule editor frames (read-only label, icon preview, match preview, smart preset box, route icon), matching the rest of the addon so clients without `BackdropTemplate` never fail while building Settings or the mailbox panel.
  - Resized the rule editor footer buttons (`Delete`, `Reset to defaults`, `Save`, `Cancel`), the `+ New rule` button and the routing resolution chip: footer/New rule buttons now use the compact button font and wider hit areas so longer FR/IT/RU labels do not clip, and the route picker is narrower to give the resolution chip more room for long localized warnings.
  - Fixed standalone `/pm` Escape handling: the settings window registers in `UISpecialFrames` before the views are built, so an open override picker or rule editor closes first and the settings window only closes on the next Escape.
  - Corrected localization key counts in the v0.6 Quick Attach design document (325 keys per locale table: 305 base + 20 cross-search, including 111 `qa*` keys).

## 0.6.0

- **Quick Attach Rules — Built-in Lockboxes + Custom Sending Rules**:
  - Added a built-in **Lockboxes** Quick Attach rule that finds lockboxes and junkboxes in bags (explicit item ID allowlist + conservative localized name-stem fallback for miscellaneous items, cached per item ID) and auto-addresses the mail to your most recently seen **Rogue alt** on the current realm, with a localized default Subject (`Lockboxes`).
  - Added up to **5 custom sending rules** with label, 12-icon palette, up to 6 name keywords, item-type chips (Any / Consumable / Trade Goods / Recipe / Gem / Equipment / Container / Misc / Quest), minimum quality, live bag-match preview, optional recipient routing (`Leave To:`, auto-route to Rogue or any of 9 professions, or a specific contact) and optional `Subject if empty`.
  - Rules are stored per realm (`PadMailDB.sendRules[realmKey]`), validated (label, criteria, keyword/rule limits, non-empty specific recipient, self-mail blocked) and managed with double-confirm delete; built-in Lockboxes routing/Subject are editable and can be reset to defaults.
  - `Reset defaults` preserves custom rules and resets the built-in Lockboxes configuration for every realm.
- **Send Mail — Dynamic Quick Attach Bar & Smarter Routing**:
  - Quick Attach bar now renders dynamically: `Lockboxes`, `Trade`, `BoE Gear`, `Consumables`, custom rules, then `Clear` (always last) — 1–5 buttons in one row, 6–10 in two balanced rows, with colored class dots for resolved routes, rich tooltips (destination, bag match count, criteria summary, action hint) and a gear button that jumps straight to `Settings → Mail Routing → Quick Attach`.
  - Shared send-rule engine handles safe source switching across rules and profession tiles: prechecks bag matches before changing anything, clears previous attachments and auto-Subject only when switching to a different/unresolved recipient, never overwrites a manually typed Subject, clears only auto-filled `To:` when a route cannot be resolved (still attaching with an amber warning), and fills Subject from the rule template or first attachment.
  - Profession tiles now use the same source-switching engine; Quick Attach and tile feedback in the tray turns amber for warnings/errors (no matches, unresolved route, full bags).
- **Settings — Mail Routing Sub-tabs & Rule Editor**:
  - Right pane now has **Mail Routing** with segmented **Professions** / **Quick Attach** sub-tabs. Professions keeps the master override toggle and compressed 9 profession rows; Quick Attach lists all editable/fixed rules with routing tags, `+ New rule`, custom counter (`n / 5 custom`) and a hint.
  - Added the rule editor popup (`DIALOG` strata, `UISpecialFrames`, gamepad-navigable, combat-safe auto-close): read-only smart preset info + routing/Subject/Reset for built-in Lockboxes; full editing controls with inline validation for custom rules.
  - Standalone `/pm` window shares the same sub-tabs and editor; popups close on subtab switch, tab switch, window close, combat or `PAD2`.
- **Localization**:
  - Added 111 `qa*` strings translated across all 11 locales (enUS, plPL, deDE, frFR, esES, ptBR, itIT, ruRU, koKR, zhCN, zhTW) and synced the v0.6 design mock i18n data.
- **Docs & Verification**:
  - Updated the v0.6 Quick Attach design document with implementation notes/deviations (lockbox name fallback without tooltip scan, cyclic route pickers, editor layout).

## 0.5.7

- **Global Search Tab (4th Side Tab: Inbox | Send Mail | Global Search | Settings)**:
  - Added cross-source realm item search across cached incoming mail, banks (PadBank) and bags (PadBag), with unified all-character or per-character scope and source filter toggles (Mail / Banks / Bags).
  - Responsive item grid with source mini-badges (bag / bank / mail), source-aware tooltips, pagination, and a breakdown list on the right with Shift+Click item links; fully localized across all 11 client locales.
- **Native Blizzard Controls, Parchment UI & Input-Mode Hints**:
  - Rebuilt checkboxes, arrow/dropdown/close controls and parchment panes on native Blizzard widgets/atlases where available with Classic/Forever fallbacks, plus refreshed typography and panel scale/alpha handling.
  - Added live input-mode detection (gamepad vs mouse & keyboard): hints, tooltips and prompts follow the active input device and refresh on `GAME_PAD_ACTIVE_CHANGED` / `INPUT_DEVICE_INTERFACE_TRANSITION`.
- **Inbox Cache, Optimistic Alt Mail & Performance**:
  - Cached incoming mail snapshots per character (preserved on Reset Defaults) so Global Search works away from the mailbox; guarded against overwriting snapshots before server inbox data arrives.
  - Recorded optimistic mail delivery into own alts' inbox cache immediately on `MAIL_SEND_SUCCESS` (reconciled on the alt's next inbox update).
  - Memoized cross-source search indexes and cached Global Search layout geometry to reduce per-frame layout work.
- **Localization, Packaging & CI**:
  - Translated the C.O.D. gamepad warning to all locales and fixed the Polish translation of `Override profession mails` ("Ręczne adresowanie profesji").
  - Added `LICENSE` (GPL-3.0), declared optional companions `PadBag`, `PadBank`, `ConsolePort` in the TOC, and added a GitHub Actions `validate` workflow (package check + Lua 5.1 syntax check).
- **Repository / Design Only (not shipped in the addon ZIP)**:
  - Added an interactive UI mock, 11-language localization data and design notes for the planned v0.6 Quick Attach rules (built-in Lockboxes quick attach + custom sending rules) under `tools/mock/`.

## 0.5.6

- **To: Dropdown & Profession Override Picker Click Fix (WoW Forever 16001 / Retail)**:
  - Removed the full-screen invisible click-outside catcher `Button` entirely and replaced it with a `GLOBAL_MOUSE_DOWN` click-outside watcher so nothing can ever sit above dropdown rows and swallow hover/clicks.
  - Reparented `PadMailToDropdown` and `*OverridePicker` directly to `UIParent` on `DIALOG` strata (`level 100`, scale-synced to host window) and explicitly synchronized every interactive child button/row to `DIALOG` (`level 105`, remove button `level 110`) on open.
  - Closed active popups automatically when dragging `PadMailPanel`, and added `/pm dbgdrop` diagnostic command.

## 0.5.5

- **Mouse & Keyboard Audit, Dropdown Fix & Combat Safety**:
  - Fixed clicking recipients (alts/contacts) in the `To:` dropdown and Settings Profession Override Picker: moved the click-outside catcher to `HIGH` (`level 10`) and popups (`PadMailToDropdown`, `*OverridePicker`) to `DIALOG` (`level 20`) with `SetFixedFrameStrata(true)` and `Raise()` so `SetToplevel(true)` can never push the dropdown underneath its own invisible catcher.
  - Removed `EnableKeyboard(true)` / `OnKeyDown` interception from `PadMailPanel` and `PadMailSettingsWindow` and registered popups and standalone settings in `UISpecialFrames` so `Esc` closes popups/windows cleanly and `WASD` / action keys are never blocked in combat.
  - Prevented Blizzard's hidden `SendMailNameEditBox` (and other hidden `SendMailFrame` editboxes) from stealing keyboard focus when switching to Send or after `MAIL_SEND_SUCCESS` (`SendMailFrame_Reset()`).
  - Improved compose UX: clicking empty padding inside `To:`, `Subject:`, multi-line `Message:` scroll area, and Settings custom nick box focuses the input immediately; focusing `To:` or pressing `Tab` closes the open dropdown; `Enter` in `Subject:` advances to `Message:`; entering combat clears EditBox focus, hides gamepad catchers, and dismisses open popups.
  - Added `tip:SetOwner(WorldFrame, "ANCHOR_NONE")` before bag tooltip scanning in `Send.lua`.
- **Item Slot Mouse Hover Highlight**:
  - Added a crisp 2px golden hover border and soft additive icon sheen on Send Mail attachment slots and Mail Reader attachment slots so hovered items are immediately visible.

## 0.5.4

- **Bottom Stats Footer & Compact Top Quick Collect Strip**:
  - Moved all summary statistics (mail count, total gold, expiring/COD counters, attachment/postage readout, version/realm on Settings, and free bag slots) out of the top header into the unified bottom footer bar (`self.tray`), with centered transient status/tips and clean full-width progress bar takeover during batch looting.
  - Replaced the bulky right-hand Quick Collect column with 5 compact horizontal Quick Collect icon+count pills (`Take All`, `Take Only Money`, `Expiring`, `AH Mail`, `Clean Empty`) nestled beside the portrait on the Inbox tab — freeing 100% full window width for Incoming Mail (`6` rows/page) and the inline full-width Mail Reader (`12x1` single-row attachments).

## 0.5.3

- **Pixel-Exact Rounded Selection Highlight Fix**:
  - Replaced `BackdropTemplate` (`UI-Tooltip-Border`) on the gamepad selection cursor with a pure GPU-anchored `2px` rounded golden frame (`+2px` hug, `3px` smooth rounded corner bevels, subtle amber outer glow) to eliminate WoW `BackdropTemplate` stale-size / stretched-border glitches when switching between wide rows, buttons, and small slots.
  - Parented `PadMail`'s selection highlight to the host/popup frame (never to scroll children), added `pmHighlightFrame` to `To:`, `Subject:`, multi-line `Body:` compose boxes and the Settings override input, aligned `toBox` / `subjBox` with `TOPLEFT`/`TOPRIGHT`, and added `Gamepad:SyncSelection()` on refresh so the cursor never lingers on empty/hidden rows or stale sizes.

## 0.5.2

- **Mailbox Escape Reopen Fix**:
  - Closing the mailbox with `Escape` (or `[B]`) now calls `C_PlayerInteractionManager.ClearInteraction(Enum.PlayerInteractionType.MailInfo)` before `CloseMail()`, dismisses Blizzard's `MailFrame` cleanly in Keyboard & Mouse mode (and lets Blizzard's untainted `CloseWindows()` handle any lingering `MailFrame` in Gamepad Mode with zero taint), and adds `PLAYER_INTERACTION_MANAGER_FRAME_SHOW` / `MailFrame:OnShow` reopen guards so clicking the mailbox again always reopens `PadMail`.
- **Automatic Gamepad vs Keyboard/Mouse Mode Detection**:
  - Fixed `Compat.IsGamepadMode()` false positives when `GamePadEnable` CVar is enabled while actively playing with mouse & keyboard; added `InputUtil.IsGamepadUIEnabled` and live `GAME_PAD_ACTIVE_CHANGED` / `INPUT_DEVICE_INTERFACE_TRANSITION` mode switching (`Panel:OnInputModeChanged`) that cleanly clears controller focus, hides the prompt bar/glow, and restores the `[X]` close button on switch to Keyboard & Mouse.
- **Keyboard & Mouse UX Polish**:
  - Added right-click quick-loot on Inbox rows (with C.O.D. protection), mouse-wheel inbox paging, smooth `Tab` / `Shift+Tab` field cycling (`To -> Subject -> Body`) and `Ctrl+Enter` send on Compose, `Ctrl+F` recipient focus, safe `Alt+1..3` tab switching (never steals `WASD` or `1..9` action bars), native `GameTooltip` hover popups on icon buttons and profession tiles, and contextual MKB hints in the status tray.

## 0.5.1

- **Modal & Loot Window Stacking Fix**:
  - Lowered `PadMailPanel` and `PadMailSettingsWindow` from `DIALOG` to standard `MEDIUM` strata (and floating dropdown/override popups to `HIGH`) so `LootFrame`, `StackSplitFrame`, `StaticPopup` confirmations, and `GameMenuFrame` always draw on top of `PadMail`.
  - Added automatic gamepad focus yield when Blizzard modal overlays (`LootFrame`, `GamepadLootFrame`, `StaticPopup1..4`, `StackSplitFrame`, `GameMenuFrame`) are shown.

## 0.5.0

- **Unified Pad Suite Visual Overhaul**:
  - Replaced bottom tab strip with Baganator-style protruding **Left Side Icon Tabs** (`Inbox`, `Send Mail`, `Settings` cycled with `LB`/`RB`) with active golden accent bars and hover tooltips.
  - Docked the floating gamepad prompt bar flush (`-6px`) beneath the window frame.
  - Switched gamepad selection highlight to rounded golden tooltip borders (`UI-Tooltip-Border`) with subtle warm glow across the entire UI.
- **Icon-First & Compact Controls**:
  - Streamlined Quick Collect tiles, Quick Attach buttons, and compact **`5x2` Send by Profession** icon tiles (`34px` height) to reduce visual clutter and give more breathing room to mail & compose views.
- **PadBag & PadBank Integration**:
  - Unified `LT` / `RT` / `R3` window focus switching between `PadMail` and `PadBag` (with zero-taint Bag Focus Mode and `R-Stick Left/Right` inbox paging).
  - Added non-overlapping side-by-side docking when `PadBag` or default bags are open alongside `PadMail`.

## 0.4.0

- **Inbox & Batch Engine**:
  - Fixed Cyrillic/UTF-8 Auction House sender matching using `Compat.LowerUTF8`.
  - Unified expiring mail boundary checks (`Engine.IsExpiring`) across collection, warnings, inbox rows, and mail reader.
  - Fixed 62-second infinite `CheckInbox` refresh loop when 50+ mails remain skipped (e.g., C.O.D. or full bags) and prevented premature refresh-wait cancellation.
- **Inline Mail Reader**:
  - Adaptive 16-slot attachment grid (`8x2 @ 36px` on Retail, `6x2 @ 44px` on Classic) eliminating bottom action button overlap.
  - Added visible `^` / `v` scroll controls when message text overflows and single-line truncation on `From:`/`Subject:` headers.
  - Added 4-second double-confirm C.O.D. item purchase guard (works on both mouse and gamepad `[A]`) and smart initial gamepad focus (`GetPreferredFocusNode`).
- **Send Mail & Professions**:
  - Added **Inscription** as a 9th profession (`3x3` profession grid on Send Mail and 9-row Profession Mail Routing in Settings).
  - Enabled Retail **Reagent Bag #5** scanning, Warbound/Account-bound mailable item support, `GetItemInfoInstant` fallback for uncached items, and verified attachment count increments.
  - Excluded spell reagents (`classID == 5`) from Trade Quick Attach; switching profession tiles now clears prior profession attachments cleanly.
  - Added self-mail guard (UTF-8 & `Name-Realm` aware), 4-second double-press confirmation for gold/C.O.D. sends, deferred recent recipient recording until `MAIL_SEND_SUCCESS`, and live `UI_ERROR_MESSAGE` send failure feedback.
  - Wrapped multiline message compose in a clipped `ScrollFrame`, paginated the `To:` dropdown (>6 contacts with `<`/`>`, mouse wheel, click-outside close, and `[x]` delete for recent contacts), fixed postage overlap, and added a `-1g` Quick Gold button.
- **Settings, Fonts & Gamepad**:
  - Fixed Settings D-Pad Left/Right trap on toggle rows so gamepad users cross smoothly between Left and Right panes; picker close now restores focus to the clicked profession row.
  - Paginated Profession Override Picker (>5 alts), added self-override warning/rejection, exposed **Auto-collect money** and **Sound cues** toggles, and unified 5-second auto-disarm Reset Defaults across Tab 3 and `/pm`.
  - Fixed CJK font probe false positives on Western clients (`Fonts:HasFontFile` / `CanRenderLocale` / `ns.GetAvailableLocales()`) and applied custom font objects to window titles (`PadMailPanel` & `/pm`).
  - Synced `/pm` standalone window scale & saved position, auto-hid `/pm` when opening a mailbox, fixed `PadMailPanel` viewport clamping at 135% scale (keeping bottom tabs and gamepad prompt bar on screen), recursively disabled/restored phantom Blizzard `MailFrame`/`OpenMailFrame` child mouse hitboxes without taint, and fixed gamepad `[B]` (`PAD2`) escape from focused PadMail `EditBox`es.

## 0.3.0

- Added **Auto-open bags at mailbox** (`autoOpenBags = true`, configurable in Settings), a **Bags** button in the bottom tray, and zero-taint gamepad **Bag Focus Mode** (`R3` / `RT` on Send Mail to browse Blizzard Bags or Baganator and return with `R3`/`LT`/click).
- Added full localization for all World of Warcraft client locales: **English** (`enUS`/`enGB`), **Polski** (`plPL`), **Deutsch** (`deDE`), **Français** (`frFR`), **Español** (`esES`/`esMX`), **Português** (`ptBR`/`ptPT`), **Italiano** (`itIT`), **Русский** (`ruRU`), **한국어** (`koKR`), **简体中文** (`zhCN`), and **繁體中文** (`zhTW`), with live switching in Settings and localized Auction House sender matching.
- Extended `Fonts.lua` to handle Central European (`plPL`), Cyrillic (`ruRU`), and CJK (`koKR`/`zhCN`/`zhTW`) script fallbacks cleanly.
- Expanded `.toc` client support and Retail `C_Item.GetItemQualityColor` compatibility across Classic Era (`1.15.9`), WoW Forever (`1.60.1`), TBC (`2.5.6`), WotLK Classic (`3.4.5` & `3.80.2`), Cataclysm (`4.4.2`), MoP (`5.5.0`/`5.5.4`), and Retail Midnight (`12.1.x`–`12.2.0`).

## 0.2.1

- Fixed `C stack overflow` after sending mail: removed `ClearSendMail()` from `Send:ResetState()` (WoW fires `MAIL_SEND_SUCCESS` synchronously inside `ClearSendMail()`) and added a re-entrancy guard on `MAIL_SEND_SUCCESS`.

## 0.2.0

- Added automatic profession detection per alt (`C_SkillInfo`, `GetProfessions`, `GetSkillLineInfo`) across WoW Forever, Classic, and Retail.
- Added **Send by Profession** 4x2 quick-attach grid on Send Mail: colored tiles (with class dot) auto-address to the highest-skill alt and attach matching non-bound reagents & recipes; grey tiles indicate no alt detected; live banner & hover show target alt & skill.
- Added **Settings** as the 3rd bottom tab (`Inbox | Send Mail | Settings`) sharing a single DRY dual-pane UI with `/pm`, including **Override profession mails** with per-profession alt dropdown + optional manual custom nick input.
- Added **To:** combo input + Alts dropdown (showing class-colored alts with detected professions + manual typing option, `[Y]` shortcut on gamepad).
- Added native icons to **Quick Attach** (`Trade`, `BoE Gear`, `Consumables`, `Clear`) and **Mode: Gold / Mode: C.O.D.** buttons.
- Added full WoW Forever (`RegionalUniqueNamesEnabled`) two-word character name support (`First Surname`) and region/ruleset alt buckets (`EU-RP:Alliance`, etc.) with automatic cleanup of truncated legacy entries.
- Fixed multi-return `UnitClass("player")` capture so alt class colors save accurately for every class.
- Major performance & GC optimizations: partitioned `Panel:Refresh()` to the active tab with frame coalescing, eliminated per-frame refreshes while waiting for >50 mail `CheckInbox` cooldown, cached profession lookups, debounced `SKILL_LINES_CHANGED` outside combat, and reduced `Engine:Scan` & `Gamepad:SyncBridge` allocations.

## 0.1.0

- Initial release of PadMail: unified gamepad-first World of Warcraft mailbox replacement with full mouse & keyboard support.
- Dual-pane native WoW-styled **Inbox** (incoming mail list, `LT`/`RT` paging, inline mail & AH invoice reader) and **Quick Collect** batch engine: **Take All**, **Take Only Money**, **Take Expiring** (configurable 1–29 day threshold), **Take AH Mail**, and double-confirm **Clean Empty Mail**.
- Built-in C.O.D. protection, configurable free bag slot reserve, money-when-full fallback, and automatic pagination beyond 50 mails.
- Dual-pane **Send Mail** tab with live compose fields, 12 attachment slots, Gold/C.O.D. mode toggle, auto-recorded class-colored Alts & Recent contacts (with favorites), one-press category batch attach (**Trade**, **BoE Gear**, **Consumables**, **Clear**), and quick gold buttons (`+1g`/`+10g`/`+50g`/`0g`) using native coin icons.
- Zero-taint dual-layer gamepad capture & 2D navigation for WoW Forever (`16001`), ConsolePort & `ClassicConsoleGamepadUI` on-screen keyboard compatibility, native controller glyphs, and live-preview `/pm` Settings window in English and Polish.
