# Cannonball for iOS 6

A 32-bit iOS 6 port of [Cannonball](https://github.com/djyt/cannonball), the enhanced OutRun engine by Chris White (djyt), built with [Theos](https://theos.dev) and packaged as a Cydia `.deb` for jailbroken devices.

This repository is a **builder**: it contains the iOS front end, the build scripts and the patches. The Cannonball sources themselves are cloned from upstream at build time and are not stored here.

> **ROMs are not included.** You need your own copy of the OutRun Rev B ROM set. See [Installing the ROMs](#installing-the-roms).

## Status

- Builds for `armv7` and `armv7s` (iPhone 4S, 5 and other 32-bit iOS 6 devices)
- Tested on iPhone 5 and iPhone 4S
- iPhone 4S: runs at 60 fps with **Hi-Res off** and **Widescreen off**

## Features

- OpenGL ES 2.0 renderer
- CoreAudio (AudioQueue) sound
- On-screen touch controls, with a full D-pad in menus and left/right only while driving
- Settings and hi-scores are saved between launches
- Exit returns to the Home screen

## Requirements

On the build machine (Linux or macOS):

- [Theos](https://theos.dev) with `THEOS` exported, for example `export THEOS=~/theos`
- An iOS 6.1 SDK in `$THEOS/sdks` (for example `iPhoneOS6.1.sdk`)
- `git`, `curl`, `make`, `tar`, `patch`
- Boost headers. If none are found, the script downloads Boost 1.58.0 headers into `.boost/`. You can point at your own copy with `BOOST_INC=/path/to/boost_1_xx_0`.

On the device:

- A jailbroken iPhone, iPod touch or iPad running iOS 6.x (the package requires firmware 6.0 or later, but below 7.0)
- An installer such as Cydia or Filza, or SSH with `dpkg`

## Building

```bash
export THEOS=~/theos
chmod +x build_ios6.sh
./build_ios6.sh
```

The package is written to `packages/`. Install it with Cydia or Filza, or copy it to the device and run:

```bash
dpkg -i com.cannonball.ios6_*.deb
```

To see compiler errors without the noise, save the log and filter it:

```bash
./build_ios6.sh 2>&1 | tee build.log
sed 's/\x1b\[[0-9;]*m//g' build.log | grep -n 'error:' | head
```

### What the build script does

1. Clones `djyt/cannonball` into `cannonball-upstream/` if it is not there yet.
2. Copies the engine, frontend, hardware and top-level sources and the `res/*.bin` files into `src/main/` and `res/`.
3. Applies `patches/cannonball-ios6.patch` to the copied upstream files.
4. Applies small build-time fixups to upstream sources (for example `std::ifstream` taking a `std::string`, which the old libstdc++ does not allow).
5. Finds or downloads Boost headers.
6. Runs `make package` for `armv7` and `armv7s`.

Upstream is cloned at its latest commit. If a newer upstream commit stops building, pin a known-good one:

```bash
git -C cannonball-upstream checkout <commit>
```

### Why the build looks unusual

The iOS 6 SDK ships a GCC 4.2-era libstdc++ that lacks most of C++11's library. The compiler supports C++11 as a language, so the project works around the library instead:

- `src/main/compat/` holds small shim headers (`unordered_map`, `unordered_set`, `array`, `cstdint`) that map missing names onto Boost or C headers.
- The Makefile tells Boost which C++11 headers are missing (`BOOST_NO_CXX11_*`), so Boost uses its own implementations.
- Boost is included with `-isystem` and a few noisy warnings are disabled, so real errors stay visible.
- Apple's `MacTypes.h` has an enum constant named `shadow`, which collides with upstream's `namespace shadow`. The iOS source files rename upstream's identifier after the Apple headers are included.

## Installing the ROMs

Cannonball needs the **OutRun Revision B** ROM set (the MAME set named `outrun`). The files must be **unzipped**.

Upstream matches ROM files by their **CRC32 checksum**, not by file name, so the files must be the exact Rev B dumps. Other revisions (such as Rev A or the Japanese set) will not load.

1. Install the app and open it once. It creates this folder:

   ```
   /var/mobile/Documents/Cannonball/
   ```

2. Copy the unzipped ROM files into that folder, for example with SSH:

   ```bash
   scp epr-* mpr-* opr-* root@<device-ip>:/var/mobile/Documents/Cannonball/
   ```

3. Make sure the app (user `mobile`) can read them:

   ```bash
   chown -R mobile:mobile /var/mobile/Documents/Cannonball
   chmod 644 /var/mobile/Documents/Cannonball/*
   ```

4. Force-quit the app and open it again.

If the ROMs cannot be loaded, the app shows the reason and the end of `log.txt` on screen.

### Bundling your own ROMs (private builds)

For a personal build you can put the ROMs inside the app, so there is nothing to copy to the device afterwards:

```bash
mkdir roms                      # already ignored by git
cp /path/to/outrun-revb/* roms/ # the unzipped Rev B files
./build_ios6.sh --with-roms     # or: ./build_ios6.sh --with-roms /other/folder
```

The files are installed read-only inside the app (`/Applications/Cannonball.app/roms/`). If that folder has files, the app uses it first; otherwise it falls back to `/var/mobile/Documents/Cannonball/`.

**Do not share or publish a package built this way.** It contains copyrighted ROMs. The version gets a `+roms` suffix where Theos supports it, so you can tell these packages apart from clean builds.

## Controls

**Driving**

| Control | Action |
| --- | --- |
| LEFT / RIGHT (bottom left) | Steer |
| GAS (bottom right) | Accelerate |
| BRK | Brake |
| GEAR | Toggle low/high gear |
| START (top centre) | Start / insert coin |
| Top-left corner (invisible) | Open the menu |

**Menus**

| Control | Action |
| --- | --- |
| D-pad (bottom left) | Move up, down, left, right |
| START / GAS | Confirm |
| BRK | Brake button |

The pad switches layout automatically when you move between the menu and a race.

## Files on the device

Everything lives in `/var/mobile/Documents/Cannonball/`:

| File | Purpose |
| --- | --- |
| ROM files | The OutRun Rev B set (you provide these) |
| `config.xml` | Settings, created from the bundled copy on first launch |
| `hiscores.xml` | Hi-scores |
| `log.txt` | Written on every launch: file list with permissions and CRC32, plus ROM loader errors |

## Performance tips

- Older devices (iPhone 4S and earlier): in the in-game settings menu, turn **Hi-Res** and **Widescreen** off, then choose save. This runs at 60 fps on an iPhone 4S.
- Newer devices can keep Hi-Res (640x448) on.

## Troubleshooting

**"ROM set not found" or "could not be loaded".** Read the log on screen or open `log.txt`. Each file is listed with its size, permissions, owner and CRC32. Compare the CRCs with the `crc32:` values in the "Unable to locate rom" lines. If a file shows `OPEN FAILED: Permission denied`, run the `chown` and `chmod` commands above.

**"Error saving settings".** Make sure `/var/mobile/Documents/Cannonball/config.xml` exists and is owned by `mobile`.

**Build error about `shadow`, `<unordered_map>` or `std::forward`.** These come from the old iOS 6 C++ library. The shims and defines in the Makefile are meant to cover them. Check that you are building with the unmodified `Makefile` and a 6.1 SDK.

**Boost download fails.** Download any Boost 1.5x release yourself and run `BOOST_INC=/path/to/boost_1_xx_0 ./build_ios6.sh`.

## Project layout

```
.
├── build_ios6.sh           Build script (clone, sync, patch, build); --with-roms bundles ROMs
├── roms/                   Optional, git-ignored: your ROM files for --with-roms
├── Makefile                Theos build rules and compiler flags
├── control                 Debian package metadata
├── entitlements.plist      Signing entitlements
├── Resources/              Info.plist and app icons
├── res/config.xml          Default configuration
├── patches/                Patch applied to upstream Cannonball sources
└── src/main/
    ├── ios6/               iOS front end: app, renderer, audio, touch input
    ├── sdl2/               Replacement headers for the SDL parts upstream expects
    └── compat/             Shim headers for the old libstdc++
```

Upstream directories (`src/main/engine`, `frontend`, `hwaudio`, `hwvideo`, `directx`) and top-level upstream sources are created by the build script and are excluded by `.gitignore`.

## Limitations

- 32-bit only: it targets `armv7` and `armv7s` for iOS 6
- Menu navigation uses the on-screen D-pad; there is no tilt steering yet
- Exiting uses a private UIKit call, which works on jailbroken devices only

## License

The original code in this repository (the iOS front end in `src/main/ios6/`, the compat headers in `src/main/compat/`, the build script, Makefile and documentation) is released under the [MIT License](LICENSE).

This does **not** cover Cannonball itself:

- Cannonball is cloned from upstream at build time and is distributed under its own licence, in `docs/license.txt` of the [upstream repository](https://github.com/djyt/cannonball). It appears to be a MAME-style licence that does not allow commercial use. Read it before you redistribute anything.
- Files that mirror or modify upstream code (`patches/` and the replacement headers in `src/main/sdl2/`) may be derivative works and can fall under upstream's licence rather than the MIT licence.
- A built app or `.deb` contains Cannonball and therefore follows upstream's terms, whatever licence this repository uses.
- The OutRun ROMs and the OutRun name and artwork belong to their owners and are not part of this project.

## Credits

- **Cannonball** by Chris White (djyt): [github.com/djyt/cannonball](https://github.com/djyt/cannonball). All engine code belongs to the Cannonball project; see its repository for licence terms.
- **iOS 6 port and builder:** Farid Irwan
- OutRun is a trademark of SEGA. This project is not affiliated with SEGA, and it does not include or distribute any game ROMs.
