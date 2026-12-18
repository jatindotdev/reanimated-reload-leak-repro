# Reanimated reload leak repro

A blank Expo app that shows a retain cycle in `react-native-reanimated`. Each reload of the React instance in the same process (`reloadAppAsync()`, an `expo-updates` restart, `DevSettings.reload()`) leaves the old instance's `OperationsLoop`, `UpdatesRegistryManager`, CSS registries, `REANodesManager` and display link alive, forever.

## The cycle

`ReanimatedModuleProxy`'s constructor builds it, so every app that loads Reanimated has it:

```
UpdatesRegistryManager::registries_ ─► CSSAnimationsRegistry::loop_  ─┐
                                    └► CSSTransitionsRegistry::loop_ ─┴► OperationsLoop
OperationsLoop::updatesRegistryManager_ (shared_ptr) ─► UpdatesRegistryManager
```

When the proxy is destroyed on reload, nothing outside holds the cycle, but nothing frees it either.

## What's in it

- `expo` 59.0.4 (SDK 59 beta), `react-native` 0.89.1, `react-native-reanimated` 4.8.1, `react-native-worklets` 0.14.1, pinned exactly
- New Architecture, Hermes, Release builds
- Three modes, chosen at run time, so one build compares them:
  - `none`: Reanimated is never imported
  - `reanimated`: `react-native-reanimated` is imported; nothing animates
  - `css`: also renders one view with a CSS transition and a CSS animation (`src/css-box.tsx`)
- `src/app.tsx`: a counter screen and the reload loop (`reloadAppAsync()` from `expo`)
- `scripts/measure.sh`: cold-starts a mode, lets the app reload itself N times, measures after each reload, writes `results/<platform>-<label>.csv`
- `scripts/count-heap.sh`: counts the classes in a `heap` output (iOS)
- `patches/react-native-reanimated@4.8.1.patch`: the proposed fix

## Run it

```sh
pnpm install
```

**iOS** (simulator, Release). Counts live objects with `heap <pid>` after each reload:

```sh
pnpm ios:release
scripts/measure.sh ios none 8
scripts/measure.sh ios reanimated 8
scripts/measure.sh ios css 8
```

**Android** (emulator, release). Records `dumpsys meminfo` Native Heap Heap Alloc after each reload and checks the process stays the same:

```sh
pnpm android:release
scripts/measure.sh android none 8
scripts/measure.sh android reanimated 8
scripts/measure.sh android css 8
```

**With the fix:** add this to `pnpm-workspace.yaml`, run `pnpm install`, rebuild, and measure again with a label, e.g. `scripts/measure.sh ios css 8 css-fixed`:

```yaml
patchedDependencies:
  react-native-reanimated@4.8.1: patches/react-native-reanimated@4.8.1.patch
```

## Results

iPhone 18 Pro simulator, Release. Live objects after the cold start (0) and after reloads 1, 4 and 8. Full rows: `results/ios-*.csv`.

| Mode | Reload | `OperationsLoop`, `UpdatesRegistryManager`, CSS registries, `ViewStylesRepository` | `REANodesManager`, `IOSUIScheduler` | `CADisplayLink` | `CSSTransition`, `CSSAnimation` |
|---|---|---|---|---|---|
| none | 0 → 8 | 0 → 0 | 0 → 0 | 2 → 2 | 0 → 0 |
| reanimated | 0, 1, 4, 8 | 1, 2, 5, 9 | 1, 2, 5, 9 | 3, 4, 7, 11 | 0 |
| css | 0, 1, 4, 8 | 1, 2, 5, 9 | 1, 2, 5, 9 | 3, 4, 7, 11 | 1, 2, 5, 9 |
| reanimated + fix | 0, 1, 4, 8 | 1, 1, 1, 1 | 1, 1, 1, 1 | 3, 3, 3, 3 | 0 |
| css + fix | 0, 1, 4, 8 | 1, 1, 1, 1 | 1, 1, 1, 1 | 3, 3, 3, 3 | 1, 1, 1, 1 |

Malloc growth per reload (`heap`'s "All zones" total, reload 0 → 8):

| Mode | Without fix | With fix |
|---|---|---|
| none | 13 KB | n/a |
| reanimated | 29 KB | 10 KB |
| css | 26 KB | 8 KB |

Android 16 emulator (arm64-v8a), release, Native Heap Heap Alloc growth per reload (reload 0 → 8). Full rows: `results/android-*.csv`.

| Mode | Without fix | With fix |
|---|---|---|
| none | 62 KB | n/a |
| reanimated | 69 KB | 61 KB |
| css | 86 KB | 67 KB |

- In this blank app the leak is small, because the old objects reach little. In a larger app on Reanimated 4.7.1, `ViewStylesRepository` also held the old `UIManager`, so the cycle kept the old `RuntimeScheduler` and its queued tasks: about 19 MB per reload.
- With the fix, 20 reloads 600 ms apart (each one during a running CSS transition) finish without a crash on both platforms.

## License

MIT
