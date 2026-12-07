# Fog-project

Hide **any file** (zip, txt, mp4, ...) inside a bank of PNG images, at secret, key-dependent pseudo-random positions.

The application can be used in two ways:

| Mode | Command | Description |
|-|-|-|
| Graphical (GUI) | `python -m gui` | Desktop window (PySide6) to pick the files and folders with the mouse |
| Console (CLI) | `python -m fog` | Command-line tool; `fog` is also usable as a Python package |

Both modes use the same engine (`fog` / `wind` in `fog/fastfog.py`), so images produced by one can be read by the other.
Run the commands from the project root.

## Project structure

```
Fog-Project_POC_WIP/
├── fog/                    # engine, no graphical dependency
│   ├── fastfog.py          # hide / recover algorithm + command line
│   ├── __init__.py         # exposes fog() and wind()
│   └── __main__.py         # python -m fog
├── gui/                    # graphical interface (PySide6)
│   ├── app.py              # main window
│   ├── theme.py            # dark theme, title bar, alerts, side drawers
│   ├── tour.py             # guided tour
│   ├── i18n.py             # English / French texts
│   ├── paths.py            # location of the assets (sources or PyInstaller build)
│   ├── device.py           # phone layout (--mobile)
│   ├── __main__.py         # python -m gui
│   └── ui/                 # Qt Designer file and generated code
│       ├── first-ww.ui
│       └── main_window_ui2.py
├── assets/
│   ├── logo.png
│   ├── icon.png            # window icon
│   └── icon.ico            # icon of the .exe
├── mobile/                 # Flutter app for Android / iPhone (see mobile/README.md)
├── packaging/
│   ├── app.spec            # PyInstaller: pyinstaller packaging/app.spec
│   └── version_info.txt    # version shown in the .exe properties
├── requirements.txt
├── LICENSE.md
└── Readme.md
```

## Installation

Console only:

```
pip install pillow pycryptodome
```

Graphical interface (adds PySide6):

```
pip install pillow pycryptodome PySide6
```

or install everything from `requirements.txt`:

```
pip install -r requirements.txt
```

## Graphical usage

```
python -m gui
```

The window has two parts:

- **Encrypt** (hide a file):
  1. Type the key twice (key + confirmation).
  2. Click **Select File** and choose the file to hide.
  3. Under **Input images**, click **Add more** to add `.png` images or folders of images (the bank of cover
     images). The field shows the capacity (1 bit per pixel); once the file to hide is chosen, a green
     **✓ OK** means it fits, a red value shows how much room is missing. The list button shows every source
     with its size on disk and its capacity, and lets you remove some (or all).
  4. Choose the output folder (it must differ from the folders of the input images).

  **Non-native images** (switch under *Nonce in the metadata*): when it is on, JPG, TIFF, BMP and WEBP images can
  be added too. They are converted to PNG during the encryption (the original files are not modified) and the
  output images are PNG. The converted formats are chosen in **Settings > Image conversion** (all by default).
  5. Click the encrypt button. Only the names are shown; the folder button next to each field shows the full path.
- **Decrypt** (recover a file):
  1. Under **Input images**, click **Add more** to add the images produced by the encryption: one or more
     folders and / or single PNG images (exactly those images, no more, no less). The list button shows
     them and lets you remove some. Then choose the output folder.
  2. Type the key. The **Nonce** field is optional: leave it empty unless the PNG metadata was stripped.
  3. Click the decrypt button. The path of the recovered file is displayed.

Errors (wrong key, missing images, message too large, ...) are shown in a dialog box.

## Mobile app (Android / iPhone)

The `mobile/` folder holds a Flutter app with the same features, **compatible both ways** with this PC version:
images made on a PC can be decrypted on the phone, and the other way round. Its engine is a bit-for-bit port of
`fog/fastfog.py`, checked against it by tests. See [mobile/README.md](mobile/README.md) (build, tests).

On a PC, the phone layout of the desktop app can also be tried with `python -m gui --mobile` (Pixel 7 size).

## Windows executable

Build a single `FogProject.exe` (no Python needed on the target computer, no console window):

```
pip install pyinstaller
pyinstaller packaging/app.spec --noconfirm --clean
```

The file is written to `dist/FogProject.exe` (`build/` and `dist/` are ignored by git).
The executable is not signed, so Windows SmartScreen may show a warning the first time
("More info" > "Run anyway"). When the version changes, update `VERSION` in `gui/app.py`
and `packaging/version_info.txt`.

## Console usage

### Hide a file

```
python -m fog hide message.zip bank/ output/
```

- `message.zip`: the file to hide (any type, no need to zip it).
- `bank/`: folder containing the `.png` images used as cover. Every image must be different from the others.
- `output/`: folder where the new images are written (it must differ from the bank).
- The key (password) is asked at the prompt, or given with `--key`.

Then send **all the images of the output folder** to the receiver, and give them the key through another channel. The message length no longer needs to be sent: it is stored inside the hidden data.

Options:

| Option | Effect |
|-|-|
| `--key KEY` | Give the key on the command line instead of the prompt |
| `--add SOURCE` | Add another folder or PNG image to the bank (repeatable): `--add more_images/ --add photo.png` |
| `--convert FORMATS` | Also use these image formats, converted to PNG: `jpg`, `tiff`, `bmp`, `webp` (e.g. `--convert jpg,webp`) |
| `--ext EXT` | Record this extension instead of the one in the file name |
| `--no-nonce-metadata` | Do not write the nonce in the PNG metadata; it is printed instead (see below) |

### Recover a file

```
python -m fog extract output/ result/
```

The file is written as `result/out.<extension>` (for example `out.zip`, `out.mp4`, or just `out` if the original had no extension).

Options:

| Option | Effect |
|-|-|
| `--key KEY` | Give the key on the command line instead of the prompt |
| `--add SOURCE` | Another folder or PNG image of the set (repeatable), if the images are not all in one folder |
| `--nonce B64` | Nonce to use when the metadata was stripped or not stored |
| `--output-name NAME` | Base name of the recovered file (default: `out`) |

### Python

```python
from fog import fog, wind

nbytes, nonce = fog("my key", "message.zip", "bank", "output")   # hide
path = wind("my key", "output", "result")                        # recover
```

`fog(key, message, image_bank, destination, extension=None, store_nonce=True)` (`image_bank`: a folder, or a list of folders and / or PNG files) returns the number of embedded bytes and the nonce (base64).
`wind(key, directory, outputdirectory, output_name="out", nonce=None)` (`directory`: a folder, or a list of folders and / or PNG files) returns the path of the recovered file.

## Warnings

- **Use exactly the images that were produced.** The folder given to `extract` must contain only those PNGs. A missing or extra image gives an error (`no valid hidden data found`). File names and listing order do not matter, so renaming files is fine.
- **Images must stay lossless PNG and unmodified.** JPEG conversion, resizing, screenshots, filters or re-compression destroy the data. The program detects it and refuses to output a corrupted file.
- **Metadata can be stripped by some platforms** (messengers, social networks). If that is a risk, hide with `--no-nonce-metadata`, keep the printed nonce, and give it to `extract` with `--nonce`. Without the nonce the message cannot be recovered.
- **Capacity is 1 bit per pixel**, minus a fixed overhead of a little over 22 bytes (type, size, authentication tag). The program stops with an error if the message does not fit.
- **Choose a long passphrase.** The key is the only secret.
- **Very large images are accepted but costly.** Images of about 89 million pixels or more (≈ 9460 × 9460) are
  flagged with a warning (⚠ in the GUI, `Warning:` in the console): they need a lot of memory (about 4 bytes per
  pixel) and time. If memory runs out, the program stops with a clear error instead of crashing.

## Objectives

The goal of this project is to hide a file of any type into a bank of images, so that it can only be found with the key.

The program has two main functions:
- `fog`: hide the message
- `wind`: uncover the message

## How does it work?

### 1. Keys

A random 24-byte nonce is drawn. The key is stretched with scrypt (salt = nonce) into 64 bytes: 32 bytes for XChaCha20 and 32 bytes for an HMAC.

### 2. Image order

Images are sorted by the SHA-256 of their pixel data with the red least-significant bits cleared. Embedding does not change this value, so the receiver gets the same order without needing file names or metadata. All images are then seen as one long run of pixels.

### 3. What is hidden

The hidden data is a bit stream:

```
[flag: 1 bit] [file type] [message size] [tag: 16 bytes] [data]
```

| Field | Content |
|-|-|
| Flag | `0` = standard (extension is exactly 3 bytes), `1` = non-standard |
| File type, standard | The 3 extension bytes |
| File type, non-standard | letter, extension length (ASCII digits), letter, then the extension bytes |
| Message size | letter, size in bytes (ASCII digits), letter |
| Tag | HMAC-SHA256 of flag, extension and data, truncated to 16 bytes |
| Data | The file content |

The delimiter letters are random `a-z`, digits are `0-9`, so each field ends unambiguously. A file with no extension is non-standard with length `0`. The extension is the text after the last dot (`a.tar.gz` is stored as `gz`), at most 255 bytes.

### 4. Where it is hidden

The XChaCha20 keystream drives a partial Fisher-Yates shuffle over all the pixels of all the images. This gives a secret sequence of distinct positions, so no two bits ever share a pixel. Bit number *i* of the stream goes into the red least-significant bit of the pixel at position number *i*. Nothing else in the images changes.

The j-th position does not depend on the message length, so the receiver can read the header first, learn the size, then read exactly the rest.

### 5. The nonce

By default the nonce is stored in each PNG as a `Nonce` text chunk. With `--no-nonce-metadata` it is only printed.

### 6. Recovering

The receiver rebuilds the same image order, the same keys and the same positions, reads the bits, then recomputes the HMAC. If it does not match (wrong key, wrong or incomplete images, modified images), the program stops with an error instead of writing a corrupted file.

## Why?

I think it is an interesting means of obfuscation: positions come from a cryptographically secure pseudo-random generator, so without the key the information is simply lost in the bank of images.

It sits between encryption and obfuscation: the message itself is not encrypted, but it is hidden at secret positions and authenticated.

What someone can see without the key:
- the nonce, if it is stored in the metadata (it is not secret and does not help without the key)
- the set of images

The size, the file type and the image order are not stored in the metadata any more; they are inside the hidden data or derived from the pixels.

The best way to recover the message is to find or guess the key. Otherwise it is out of reach.

### Limits

- This is classic LSB steganography: statistical analysis of the images can reveal that they were modified, even without knowing where.
- The hidden bits are not encrypted. Their confidentiality rests on the secrecy of the positions.
