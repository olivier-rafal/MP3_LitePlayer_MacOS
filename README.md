# MP3_LitePlayer_MacOS
Simple MP3 player for MacOS, no ads, no fancy library management, just drag & drop files or folders and play them!

- Play files or folders (subfolders included), in file name order or shuffled
- Playlists, kept between sessions; drop files on an open playlist to add them
- Open MP3s or folders from the Finder ("Open With", or drop them on the app icon)
- Space to play/pause, ⌘O to open, keyboard and headset media keys

The interface is in French.

## Install

Requires macOS 14 or later and Apple's Command Line Tools (`xcode-select --install`).
Xcode is not needed. Tested on macOS 26, Apple Silicon.

```bash
git clone https://github.com/olivier-rafal/MP3_LitePlayer_MacOS.git
cd MP3_LitePlayer_MacOS
./build.sh install
```

This builds the "Lecteur MP3" app for Apple Silicon and copies it to `/Applications`.
`./build.sh test` checks file scanning, play order, playback (silently) and playlist saving.

## License

[MIT](LICENSE)
