<div align="center">

<img src="docs/icon.png" width="128" alt="Polka icon">

# Polka

**A free, limitless drag-and-drop shelf for macOS.**<br>
Shake your mouse while dragging — a shelf appears. Drop files in, gather more, drag them all out where you need them.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-native-F05138?logo=swift&logoColor=white)
![No limits](https://img.shields.io/badge/shelves-unlimited-8A5CF6)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)

[Download](https://github.com/kvakaa/polka/releases/latest) · [Features](#features) · [Shortcuts](#shortcuts) · [Build from source](#build-from-source) · [Русский](#по-русски)

<br>

<img src="docs/hero.jpg" alt="Polka shelves on the desktop" width="100%">

</div>

## Why

Moving files between apps, windows, Spaces and desktops is clumsy when both ends aren't visible at once. Polka gives you a temporary floating shelf: park anything there, keep collecting, then drop it all in one go. It's a lightweight, native alternative to paid shelf apps — **no item limits, no shelf limits, no subscription, no account.**

## Features

### The shelf
- **Shake to open** — start dragging anything and wiggle the cursor; a shelf pops up right under it, splashing in like a drop of liquid.
- **Bring anything** — files, folders, links (saved as `.webloc`), selected text (`.txt`), images from the browser, attachments from Mail, photos from Photos.
- **Stack view** — a minimal stack that shows what's inside. Drag the stack to take everything; **click it** to see each file and its actions.
- **Gone when done** — drag your files out and the empty shelf disappears. Shook it by accident? Let go anywhere else and it vanishes too.
- **Move it anywhere** — grab a shelf by its edge and park it where you like.
- **Unlimited** — as many shelves and files as you want. Pin a shelf to keep it around.

### Actions — one click away
| | |
|---|---|
| **AirDrop & Share** | Send everything (or the selection) straight from the shelf |
| **Compress to ZIP** | Several files → one archive, ready to attach |
| **Combine into PDF** | Merge images and PDFs into a single document |
| **Extract Text (OCR)** | Pull text out of screenshots, photos and PDFs (English & Russian) into your clipboard |
| **Convert images** | JPEG / PNG / HEIC, or shrink to 50%, 1920 px, 1080 px |
| **Quick Look** | Press <kbd>Space</kbd> to preview |
| **Copy / Move to folder** | Or reveal in Finder, copy paths, move to Trash |

### Extras
- **Liquid Glass** — native macOS glass; one slider goes from crystal clear to fully matte.
- **Screenshot to shelf** — capture any area straight onto a new shelf.
- **Clipboard to shelf** — turn whatever you copied into a draggable file.
- **Recent shelves** — closed shelves are remembered; reopen them from the menu bar.
- **Follows your files** — if a file is moved or renamed, the shelf keeps pointing to it.
- **Merge & split** — pull items between shelves, split the selection into a new one, or merge all shelves.
- **Finder integration** — right-click → Services → *Add to Polka*, or *Open With → Polka*.
- **Survives restarts** — shelves come back after a reboot. Launches at login.
- **English & Русский** interface.

<div align="center">
<img src="docs/glass.jpg" alt="Liquid Glass from transparent to matte" width="100%">
</div>

## Shortcuts

**Anywhere**

| Shortcut | Action |
|---|---|
| Shake while dragging | Open a shelf under the cursor |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd><kbd>D</kbd> | New shelf |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd><kbd>V</kbd> | Shelf from clipboard |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd><kbd>S</kbd> | Screenshot an area to a shelf |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd><kbd>B</kbd> | Show / hide all shelves |

**Inside a shelf**

| Shortcut | Action |
|---|---|
| Click the stack | Show files & actions |
| <kbd>Space</kbd> | Quick Look |
| <kbd>⌘</kbd><kbd>A</kbd> / <kbd>Esc</kbd> | Select all / deselect |
| <kbd>⌫</kbd> / <kbd>⌘</kbd><kbd>⌫</kbd> | Remove from shelf / move to Trash |
| <kbd>⌘</kbd><kbd>C</kbd> / <kbd>⌘</kbd><kbd>V</kbd> | Copy files / paste into shelf |
| Right-click | All actions |

<div align="center">
<img src="docs/settings.jpg" alt="Settings" width="70%">
</div>

## Install

1. Download `Polka.zip` from the [latest release](https://github.com/kvakaa/polka/releases/latest) and move **Polka.app** to `/Applications`.
2. Polka isn't notarized by Apple, so the first launch needs one extra step: **right-click Polka → Open → Open**.
   Or in Terminal: `xattr -dr com.apple.quarantine /Applications/Polka.app`
3. On first launch Polka asks for everything it needs at once:
   - **Desktop / Documents / Downloads** — so shelves can keep track of files you drop;
   - **Screen Recording** — only for *Screenshot to shelf*;
   - **Login item** — to start with your Mac.

   No Accessibility access needed — shake detection works without it. You can check every permission in *Settings → Permissions*.

## Build from source

Requires macOS 14+ (Apple silicon) and Xcode 26 or newer (for the Liquid Glass APIs). No Xcode project, no dependencies.

```bash
git clone https://github.com/kvakaa/polka.git
cd polka
./build.sh            # builds build/Polka.app
./build.sh --install  # builds, installs to /Applications and launches
```

README images are rendered from the real UI code: `./tools/make_mockups.sh`.

<details>
<summary><b>Project layout</b></summary>

| File | What's inside |
|---|---|
| `Sources/App.swift` | App delegate, menu bar item, global hotkeys, keyboard handling |
| `Sources/DragWatcher.swift` | Shake & screen-edge detection during any drag (no permissions needed) |
| `Sources/Shelf.swift` | Shelf model, persistence, history, file tracking |
| `Sources/ShelfWindow.swift` | Floating glass panel, drop-in animation, drop handling |
| `Sources/ShelfView.swift` | SwiftUI shelf UI, drag-out source, thumbnails |
| `Sources/Actions.swift` | ZIP, PDF, OCR, image conversion, sharing, menus |
| `Sources/Settings.swift` · `Permissions.swift` | Settings window and first-launch permissions |
| `Sources/Mockups.swift` | Renders the README images (`-D MOCKUPS` builds only) |

</details>

## По-русски

**Polka** — бесплатная полка для файлов на macOS без каких-либо лимитов. Начните тащить файл и встряхните мышь — появится полка. Бросьте туда файлы, соберите ещё, а потом перетащите всё разом куда нужно.

- Встряхивание при перетаскивании, анимация появления «из капли», свободное перемещение полки.
- Клик по стопке — список файлов и действия: AirDrop, ZIP, PDF, распознавание текста (OCR), конвертация картинок, быстрый просмотр.
- Liquid Glass с ползунком «прозрачный ↔ матовый», снимок экрана и буфер обмена прямо на полку, история полок, автозапуск.
- Язык интерфейса переключается в *Settings → Language → Русский*.

Установка — см. раздел [Install](#install): скачайте релиз, переместите в «Программы», при первом запуске — правый клик → «Открыть».

## License

[MIT](LICENSE) © 2026 Aleksander
