# Hanji Companion · 函吉的小日子

**[繁體中文](README.md) · English**

Four cats, one cozy corner of your Mac. Hanji Companion is a native macOS desktop pet app where Hanji, Ganma, Olen, and Tudou wander, eat, drink, nap, play, and keep each other company.

**Completely offline. No ChatGPT account, API key, subscription, or AI setup needed.** Built with Swift, SwiftUI, and AppKit.

![The home and its shared item shelf](docs/images/home-en.png)

## Download and install

Download `HanjiCompanion-1.4.0-macOS-arm64.zip` from the [latest release](https://github.com/stephenlin0307-dot/hanji-companion/releases/latest). Unzip it and move `函吉的小日子.app` to Applications.

- Requires an **Apple Silicon Mac running macOS 13 or later**. The supplied build does not support Intel Macs.
- Install in `/Applications` so other user accounts on the same Mac can open it. Each account has separate progress, settings, and collections.
- The app has its own Dock icon. Right-click the icon and choose **Options → Keep in Dock** to keep it there.
- Closing the home window leaves the desktop cats running. Press **⌘Q** to quit completely.
- This build is ad-hoc signed and has **not been notarized by Apple**. macOS may show an unidentified-developer warning. You can also build it from source below.

## Choose your language

Use the **🌐 Language** menu below the Hanji logo in the sidebar, or the same control in **Settings**. Choose **繁體中文 / English / 日本語 / 한국어**.

The interface, item descriptions, desktop context menus, and menu-bar controls update immediately. Your choice is saved for the current macOS account. On first launch, the app uses a supported system language, falling back to English if none matches. Switching languages or updating the app keeps your progress, collection, and item positions.

The app name shown by Finder and the Dock follows macOS language settings.

## Meet the cats

| Name | 中文名字 | Appearance |
| --- | --- | --- |
| Hanji | 函吉 | Cream-colored folded ears |
| Ganma | 柑罵 | Dark tabby |
| Olen | 黑輪 | Sleek black coat |
| Tudou | 土豆 | Lean orange-and-white coat |

All four cats have the same 104-frame animation specification. They express themselves with movement and soft meows, without dialogue bubbles or status badges.

## Spend time together

- Send individual cats to the desktop, or use **All to desktop** and **All home**.
- Offer toast, kibble, or water. Move an item near the cat you want to interact with; you do not need to select its card first.
- Move the feather wand with your mouse. Nearby cats follow it and reach out with their paws.
- Purchased items appear alongside everyday tools in **Our home**. Drag a purchased card into the room or onto the desktop, or click it to use it at home.
- Cats push and chase the yarn ball, hide and peek out of the box, hug and roll with the fish pillow, nibble the cat grass, rest on the bed, and jump onto the cat tree.
- Drag placed items to move them again. **Put items away** clears the scene while preserving your collection and saved positions. Finished food and water dishes disappear automatically.
- Earn leaf coins by caring for the cats, collecting the daily gift, or completing a focus session. Leaf coins are game points; there are no real-money purchases.

Cats also follow their own routines and spend time with one another. After a quiet spell, they may approach the edge of the active window and rub against it. Settings let you adjust this behavior, roaming, meow volume, reminders, and reduced motion. Visits and reminders pause during focus sessions. Time away never causes death or loss of your collection.

![The cats interacting with shop items](docs/images/shop-actions.png)

## Build from source

You need an Apple Silicon Mac and Xcode or Command Line Tools with the Swift compiler and macOS SDK. There are no third-party package dependencies.

```sh
git clone https://github.com/stephenlin0307-dot/hanji-companion.git
cd hanji-companion
zsh build.sh "$PWD/build"
open "build/函吉的小日子.app"
```

The script compiles the app, bundles its artwork, audio, and translations, and applies an ad-hoc signature.

## Validation

Run the core and localization tests without opening the UI:

```sh
"build/函吉的小日子.app/Contents/MacOS/HanjiCompanion" --self-test
```

UI tests open real application windows. **Always use a new, isolated save directory**, never your normal saves:

```sh
test_dir=$(mktemp -d)
"build/函吉的小日子.app/Contents/MacOS/HanjiCompanion" \
  --language-test --data-directory "$test_dir"
```

`--language-test` checks live menus, window titles, and tooltips, and renders all four pages in all four languages at two window sizes. Other available suites are `--interaction-test`, `--smoke-test`, `--meal-test`, and `--shop-test`. See [development notes](docs/DEVELOPMENT.txt) for architecture and test details.

## Data and privacy

Progress, preferences, collection, and item positions are stored only in the current account's `~/Library/Application Support/HanjiCompanion/` directory. The app does not upload data or use AI login credentials.

To approach a window, it queries only the foreground window owner's process ID and window bounds. It does not read window titles, contents, or screenshots.

The repository and release packages contain no user saves, credentials, test profiles, or private backups. A new user starts at level 1 with 60 leaf coins and an empty collection.

## Artwork, audio, and licensing

Cat and prop artwork was made from character references, with additional animation generated using OpenAI ImageGen. Generation prompts are included in the root `*PROMPT*.json` files and `ASSET-PROMPTS.txt`, with local generation paths removed.

The meow is adapted from [Meow.ogg by Dan Crosby (Dcrosby)](https://commons.wikimedia.org/wiki/File:Meow.ogg), licensed under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). The adapted sound retains that license. See [Resources/CREDITS.txt](Resources/CREDITS.txt) for attribution and modifications.

No separate open-source license has been specified for the code or other artwork. The audio is provided under its third-party license above.
