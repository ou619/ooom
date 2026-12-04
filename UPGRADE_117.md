# UPGRADE_117 — replaying the avatar work on the newest public source

## 0. The short version

The reference package is App Store **1.17 (build 15)**. The public upstream repo has
**no 1.16 or 1.17 source** — its newest tag is `1.15`, and `main` is the 1.15 release
commit. Following the instruction “找不到就用 main”, this branch is a clean replay of
our three change groups on `main`, and the resulting app still reports **1.15**.
It is not a 1.17 binary. See §1 for the evidence and §5 for what to re-check the day
the 1.17 source lands.

## 1. What the reference package says, and what upstream has

`_ref/Minis-1.17-15-unsigned.ipa` (132,711,316 bytes, 458 members):

| Key | Value |
| --- | --- |
| `CFBundleShortVersionString` | **1.17** |
| `CFBundleVersion` | **15** |
| `CFBundleIdentifier` | `com.openminis.app` |
| `MinimumOSVersion` | `16.0` |
| `CFBundleExecutable` | `Minis` |
| Embedded provisioning profile | none (unsigned) |

Upstream, at the time of this commit (2026-12-04):

```
git ls-remote --heads https://github.com/OpenMinis/OpenMinis.git
  android-1.15-tailscale-fix
  main                    1a71df0f381cefde80bf912b723de6f9831bc177
  v1.10  v1.12  v1.13  v1.14  v1.15
git ls-remote --tags  …  1.12  1.13  1.14  1.15  issue426-test   (nothing newer)
git log main -1          1a71df0  2026-10-26  Merge pull request #495 …, version 1.15
```

The 1.17 package is nevertheless genuinely newer than the public tree, not a
relabelled 1.15. It carries **115 members the public build does not** — extra
`.lproj` localisations inside `AgentWidgetExtension.appex`, `MinisScheduledWake.shortcut`,
`KaTeX/katex-options.js` — and its `Assets.car` and `alpine-rootfs.zip` differ from
ours. So the 1.17 iOS source is simply not published yet.

`models-dev-api.json` and `jieba.dict.utf8` are byte-identical between the two
packages, which is why the difference is source, not bundled data.

## 2. What was replayed

The patch set is exactly **16 existing source files + `.gitignore` + 11 new CI/doc
files = 28 paths**, applied on top of `1a71df0`. No file outside this list differs from
upstream (`git diff --name-status 1a71df0` prints 28 lines).

### 2.1 Soul avatar GIF sidecar

| File | Change |
| --- | --- |
| `src/ios/Agent/Session/SoulStore.swift` | `SoulIconImage` learns `SOUL.icon.gif`: GIF magic sniffing, `gifSidecarName`, `sidecarNames`/`isSidecarRef`, 4 MiB cap, `gifFramePixels = 192`; `SoulIconView` renders through `TimelineView(.animation)` (`SoulAnimatedIconView`) because a `UIImageView` never animated in the simulator; Reduce Motion / Low Power fall back to frame 1; the wire format never inlines a GIF (only PNG keeps the 64 KB data-URI contract) |
| `src/ios/Views/Settings/SoulSettingsView.swift` | “Choose GIF…” menu item + `fileImporter(.gif)`; a picked GIF is stored byte-for-byte instead of being re-encoded to a PNG first frame |
| `src/ios/Agent/Backup/BackupExporter.swift` | sidecar whitelist `== sidecarName` → `isSidecarRef(name)`, otherwise a GIF never leaves the device in a backup |
| `src/ios/Agent/Backup/BackupImporter+Categories.swift` | same whitelist on restore |
| `src/ios/MinisTests/Standalone/SoulIconSidecarTests.swift` | the two source-text assertions follow the new call shape (the tests read `.swift` text; they are not behavioural tests) |

### 2.2 Per-session avatars in the sidebar

| File | Change |
| --- | --- |
| `src/ios/Agent/Chat/ChatStore+Schema.swift` | `addColumnIfMissing(sessions, avatar_ref, TEXT)` — appended last, per the “there is no both-places requirement here” note in that file |
| `src/ios/Agent/Chat/ChatStore+SessionList.swift` | `sessionListSQL` appends `s.avatar_ref` (**index 19**); `decodeSessionRow` reads index 19; `updateSessionAvatar(_:ref:)` returns `Bool` and never touches `updated_at` |
| `src/ios/Agent/Chat/ChatStore+SessionQueries.swift` | `getSession(_:)` selects `avatar_ref` too — the backup exporter builds its `SessionV2` from this query, so omitting it silently dropped avatars from every backup |
| `src/ios/Agent/Chat/ChatStore+BackupRestore.swift` | restore writes `avatar_ref = COALESCE(?, avatar_ref)` in the UPDATE and adds the column to the INSERT, so an old archive cannot erase a locally-set avatar |
| `src/ios/Agent/Chat/ChatStoreModels.swift` | `var avatarRef: String?` + the hand-written `==` |
| `src/ios/Views/ContentView/Sidebar/SessionRow.swift` | 44 pt slot draws the image when `avatarRef` resolves, otherwise the original SF Symbol; `SessionAvatarFiles` (name whitelist, 192 px store size, write-then-delete) and `SessionAvatarCache` |
| `src/ios/Views/ContentView/Sidebar/SessionListRows.swift` | two items appended to the **existing** `.contextMenu` (no new gesture, so drag-to-reorder still works): choose avatar, restore default. Writes the new file, commits the reference, and only then deletes the old file; “restore default” writes `''`, not `NULL` — CloudKit maps `nil` to `.null`, which a peer reads as “this device does not know the field” |

### 2.3 App Group becomes optional

| File | Change |
| --- | --- |
| `src/ios/Shared/SharedContainerStore.swift` | new `static var containerURL: URL`: the real App Group container when the entitlement exists, else `Application Support/MinisLocalGroup` created on demand |
| `src/ios/Agent/Chat/AIChatViewModel+RequestBudget.swift` | `minisAppGroupRoot` and `minisConfigRoot` no longer force-unwrap |
| `src/ios/MinisApp.swift` | the FileProvider trace container no longer force-unwraps |
| `src/ios/FileProvider/FileProviderExtension.swift` | `providerRoot` falls back instead of trapping (a trap here makes the system retry domain registration forever) |

A free Apple ID cannot sign `application-groups`, and the old code crashed on launch
without it. With this change the app starts; iCloud sync, the Files-app share and the
Live Activity degrade, which is the accepted trade for a personal build.

### 2.4 Delivery plumbing (new files, unchanged behaviour)

`.github/workflows/ios-device.yml` (unsigned device IPA), `ios-simulator-review.yml`,
`ios-interactive.yml`, `.github/actions/build-simulator/action.yml`, the seed/proxy
helpers under `.github/ci/`, `DEVICE_BUILD.md`, this file, and two `.gitignore` lines.

## 3. How the replay was done

The previous branch was an orphan snapshot (`82354c7`), not a descendant of upstream,
so it could not be rebased with `git rebase`. The replay used the tree, not the
history:

```sh
git switch -c rebase-117 1a71df0            # real upstream main
git checkout <previous-head> -- <the 28 paths>
git diff --name-status 1a71df0              # 28 paths, all listed in §2
```

Result: a linear history whose parent is upstream `1a71df0`, with no unrelated
difference. `git diff 1a71df0..HEAD` is the complete change set; there is no third
state.

## 4. Build

`.github/workflows/ios-device.yml` is unchanged in behaviour. It now also records
`app_version` and `app_build` (read from the packaged `Info.plist`) into
`.device-build/meta.txt`, so an artifact can be matched to a version without
downloading it. Artifact name stays `minis-unsigned-ipa`, retention 3 days.

## 5. Re-check list for the day the 1.17 source appears

1. **Force-unwraps.** `grep -rnE 'containerURL\([^)]*\)[[:space:]]*!' src/ios` must
   return nothing outside tests. In 1.15 there were four: `MinisApp.swift`,
   `AIChatViewModel+RequestBudget.swift` (two), `FileProviderExtension.swift`.
2. **Column index.** `avatar_ref` is read at index **19** in `sessionListSQL`. If
   upstream inserts a column before it, `decodeSessionRow` must shift with it. The
   four hand-written SQL lists that must agree are `sessionListSQL`,
   `getSession(_:)`, the backup-restore UPDATE and the backup-restore INSERT.
3. **Soul contract.** `renderPoints = 32`, `storedPixels = 96`,
   `maxStoredChars = 64 * 1024` and the `data:image/png;base64,` prefix are a
   cross-platform contract with the Android client. Only add to it; never renumber it.
4. **Avatar file names.** The sync path accepts only
   `^session-avatar-[A-Za-z0-9]{1,32}\.png$`; keep that whitelist if the storage
   layout changes.
5. **Tests that read source text.** `SoulIconSidecarTests`, `SoulIconSourceTests`,
   `HeightCacheKeyTests`, `QueuedBubbleHeightTests`, `RetryBadgeFooterGapTests`,
   `UserAskTypographyTests`, `ContinuedCardStatusTests` assert on `.swift` file
   contents. A legitimate edit turns them red; update the assertion, never delete
   the test.
