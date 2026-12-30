# JARVIS Sound Theme for GNOME

A spoken and electronic sound theme for the GNOME desktop: your system tells you when power is connected, the battery is low, a screenshot is taken or the network drops.

- **67 events:** 53 short spoken sentences and 14 electronic tones ([full list](EVENTS.md))
- **Reversible:** your previous sound theme is remembered and one command brings it back
- **Fills GNOME's gaps:** small user services cover logout, restart, power off, network and trash sounds

> Tested on Fedora 45 with GNOME on Wayland. Other distributions are untested.

## The story

I am a Marvel fan and a Linux user, and I always loved the feeling of giving JARVIS commands. I wanted a simple way to bring a bit of that to my own desktop, and that is where the idea for this theme came from.

Later, hearing JARVIS in one of the films reminded me of an old notification sound I used to love, and I kept searching until I found it. To me, that sound captures the feeling even more than the film voice does.

I plan to keep improving this theme as much as I can, to bring it closer to the JARVIS experience.

## What's next

I will keep working on this theme as much as I can, to bring it closer to JARVIS.

Also available on [OpenDesktop / gnome-look](https://www.opendesktop.org/p/2385863/).

## Requirements

| Needed for | Tools |
|---|---|
| The theme | GNOME, PipeWire (`pw-play`), `gsettings`, `systemd` |
| Network sounds (optional) | `nmcli` |
| Trash sound (optional) | `gio` |

## Installation

Download the zip from the Releases page, extract it, open a terminal in the extracted folder and run:

```bash
bash install.sh
```

### Screenshot and device sounds (optional)

GNOME Shell plays these three from fixed files, so a theme cannot change them. This step replaces them using `sudo`, keeps the originals and re-applies the change after gnome-shell updates. It does not work where `/usr` is read-only.

```bash
bash install.sh --system-sounds
```

## Usage

| Command | What it does |
|---|---|
| `jarvis-sounds on` | Turn the theme on |
| `jarvis-sounds off` | Restore your previous theme |
| `jarvis-sounds status` | Show what is active |
| `sudo jarvis-shell-sounds off` | Restore the original GNOME Shell sounds |
| `bash install.sh status` | Show what is installed |
| `bash install.sh uninstall` | Remove everything |

## Troubleshooting

**The sounds disappeared.** Choosing an Alert Sound in Settings > Sound switches GNOME to a custom theme. Run `jarvis-sounds on` to switch back.

**Some events are silent.** Battery, call, alarm, game and similar sounds play only if your desktop or an app requests them.

## Voice and AI disclosure

The spoken sentences are AI-generated with [Chatterbox](https://github.com/resemble-ai/chatterbox) (MIT) by Resemble AI, and carry its inaudible Perth watermark. No actor's voice and no film audio is used.

## Trademarks

JARVIS and Marvel are trademarks of their respective owners. This is an unofficial fan project, not affiliated with, sponsored or endorsed by them.

## License

Sounds: CC BY 4.0. Scripts: MIT. See [LICENSE](LICENSE).
