# MacBook-style pointer acceleration on Hyprland

**Use the opt-in [PixArt pointer profile](config/trackpad-pixart.lua), not a patched system library.** Stock Hyprland can feed MacCurves' samples to the same libinput motion filter. The [per-device rule][device] targets only `pixa3854:00-093a:1343-touchpad`, not the mouse or TrackPoint. It reproduces the one-finger **curve**, not the whole macOS input stack.

Try it without changing your defaults (`-i 0` selects the current machine's only Hyprland session):

```sh
hyprctl -i 0 eval 'require("trackpad-pixart")'  # try until the next reload
hyprctl -i 0 reload                            # undo the trial
```

Compare selecting a single character with crossing the screen in one quick swipe. Two-finger scrolling in the same app should travel the same distance as before.

To keep it, add `require("trackpad-pixart")` at the end of [templates/hyprland.lua](templates/hyprland.lua) and re-render the current theme as usual. Don't edit the generated `config/hyprland.lua`. To undo a permanent change, remove the `require` and re-render.

## What goes in the profile

[Hyprland 0.57.2][hypr] accepts `accel_profile = "custom STEP Y0 Y1 …"`. `STEP` is the distance between input speeds in **device units/ms**. `Yi` is **output speed**, not a gain: at input speed `i × STEP`, libinput produces speed `Yi`. It interpolates between samples and extrapolates the last segment. With a custom profile, libinput's sensitivity slider does not change the curve. [libinput 1.32 documentation][profile]

For the default Mac tracking speed (`0.6875`), the [MacCurves patch][curve] uses:

- `D = int(25.4 × X resolution in units/mm)`, matching [libinput's touchpad DPI calculation][dpi]. Use the pad's reported horizontal axis resolution (normally `ABS_MT_POSITION_X`), **not** screen DPI or the Mac's resolution. `STEP = 0.5 × D / 1000`. On this PixArt, 2833 counts across 118 mm gives 24 units/mm, `D = 609` and `STEP = 0.3045`.
- 64 samples, at physical speeds `i × 0.5` inches/s (`i = 0…63`). Using upstream's [Python decoder][decoder], build the `0.6875` table, then `Yi = evaluate(table, 0.555 × i × 0.5) × 120 / 1000` logical px/ms. `evaluate` already includes Apple's `96/67` cursor scale. `0.555` is fitted to the reference Mac; `120` is its report rate, **not** a requirement for the Linux pad. First four samples: `0, 0.04771343, 0.10724776, 0.21460299`. The decoder's printed *gain* column is not the profile.

## Scrolling is separate

Hyprland sets `MOTION` with `accel_profile` and optionally `SCROLL` with `scroll_points`. Leaving scroll points empty uses the custom profile's identity fallback, **not** the stock touchpad slowdown. To retain the ordinary libinput 1.32 adaptive **two-finger** scroll distance, use `scroll_points = "1 0 K"`, substituting `K = 0.9 × 0.2968 × 1000 / D`. That gives `K ≈ 0.438621` on the PixArt; it adds no momentum. Hyprland doesn't expose the separate fallback curve for other paths such as unaccelerated gesture deltas. The full patch adds a two-finger glide and Apple-specific palm rules separately; its `LIBINPUT_TOUCHPAD_SCROLL=stock` and `LIBINPUT_TOUCHPAD_PALM=stock` switches disable those changes when set in the compositor's environment. [Hyprland][hypr] · [libinput scroll filter][scroll] · [MacCurves patch][patch] · [upstream limits][details]

## Evidence and trade-off

Upstream [replayed 67 MacBook Air strokes][results] against an Apple touchpad on KDE Wayland with libinput 1.32.0. At 1.2–2 in/s the patched pointer travelled **1.04×** the Mac distance vs **1.73×** stock; at the slowest speeds it undershot, and above 6 in/s there was little usable data. That's evidence for the reference Mac at one slider setting, not a measured match for a different touchpad, display scale or compositor.

The [full installer][install] builds a patched libinput (written against 1.32.0; upstream targets 1.23+) and `bash build.sh install` uses sudo to replace the distro's shared library. Its backup is under `/var/lib/libinput-macos`; `bash build.sh restore` restores the matching backup. Log out/in after either operation. Updates can overwrite it, and the script reuses an existing source checkout without switching tags: verify the version or use a fresh `SRC` before rebuilding. The full patch presents the Mac pointer curve as **adaptive**, not custom. For pointer tuning alone, prefer the device rule: no root, no library fork, and removing the rule restores the previous profile. [README][readme] · [patch][patch]

[device]: https://wiki.hypr.land/0.57.0/configuring/core/devices/
[hypr]: https://github.com/hyprwm/Hyprland/blob/11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947/src/managers/input/InputManager.cpp#L1477-L1515
[profile]: https://wayland.freedesktop.org/libinput/doc/1.32.0/pointer-acceleration.html#the-custom-acceleration-profile
[dpi]: https://gitlab.freedesktop.org/libinput/libinput/-/blob/5cf833b572f5a33663888da321dce0ba1abd82a2/src/evdev-mt-touchpad.c#L3872
[scroll]: https://gitlab.freedesktop.org/libinput/libinput/-/blob/5cf833b572f5a33663888da321dce0ba1abd82a2/src/filter-touchpad.c#L140-184
[patch]: https://github.com/NayamAmarshe/maccurves/blob/a8a1beb1789b0794e0bdec1766c7e1262456f07d/patches/libinput-macos-touchpad-accel.patch
[curve]: https://github.com/NayamAmarshe/maccurves/blob/a8a1beb1789b0794e0bdec1766c7e1262456f07d/patches/libinput-macos-touchpad-accel.patch#L683-L943
[decoder]: https://github.com/NayamAmarshe/maccurves/blob/a8a1beb1789b0794e0bdec1766c7e1262456f07d/tools/mac_curve.py
[results]: https://github.com/NayamAmarshe/maccurves/blob/a8a1beb1789b0794e0bdec1766c7e1262456f07d/docs/RESULTS.md
[details]: https://github.com/NayamAmarshe/maccurves/blob/a8a1beb1789b0794e0bdec1766c7e1262456f07d/docs/DETAILS.md
[install]: https://github.com/NayamAmarshe/maccurves/blob/a8a1beb1789b0794e0bdec1766c7e1262456f07d/build.sh
[readme]: https://github.com/NayamAmarshe/maccurves/blob/a8a1beb1789b0794e0bdec1766c7e1262456f07d/README.md
