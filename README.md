<p align="center">
  <img src="docs/icons/app-icon.png" width="420" alt="The Mic Out icon, a red stop button, at every size.">
</p>

# Mic Out

**Your microphones, out loud.** Mic Out lives in the menu bar of your Mac and plays the microphones you choose, live.
One red button silences them all.

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/screens/en-light/live.png" alt="The panel with one microphone on, its volume, its level and its output.">
      <p><b>Live.</b> Each microphone has a switch, a volume and an output.</p>
    </td>
    <td width="50%" valign="top">
      <img src="docs/screens/en-light/all-muted.png" alt="The same panel, all muted. The switches haven’t moved.">
      <p><b>All muted.</b> The switches stay where they were, ready to come back.</p>
    </td>
  </tr>
</table>

## How it works

- **Click the icon** for the panel. **Option-click it**, or press **⌃⌥⌘M** in any app, to mute everything or bring it
  back. You can change the shortcut in the settings.
- **It always starts muted**, even when a microphone was left on. New microphones are off.
- **Each microphone plays on the system output** and follows it when it changes, unless you pick another one. If the one
  you picked is unplugged, the microphone stays silent rather than play somewhere else.
- **Up to 400 %** for a shy microphone. What gets too loud is softened rather than cut off.
- **It warns you** when the Mac's microphone may howl in the Mac's speakers, when a voice is late, or when a microphone
  lowers the sound quality of your Bluetooth headphones. Any other microphone can howl too: keep it away from the
  speakers.
- **Nothing is recorded, nothing leaves your Mac.** Mic Out only changes what it plays itself: a call in another app
  still hears you after "Mute all".

Bluetooth outputs are late by nature: over 150 ms for AirPods, unless their own microphone is on. Use a wire or the Mac's own speakers to sing.

## Install

You need macOS 26 and Xcode 26.

```bash
scripts/bundle.sh
```

```bash
ditto "build/Mic Out.app" "/Applications/Mic Out.app" && open "/Applications/Mic Out.app"
```

It is signed with your own development certificate, for your own Mac. Without one, macOS asks for the microphones again
after each build.

## Change it

```bash
scripts/check.sh
```

This runs everything a pull request must pass. Tests never touch a real microphone or speaker.

| Folder | What it does |
| --- | --- |
| [`Core`](Sources/Core) | The rules: what plays, how loud, which warning. The contract between all the others |
| [`Audio`](Sources/Audio) | Lists the devices and plays each microphone through a private device of its own |
| [`Screens`](Sources/Screens) | The panel and the settings, in English and French |
| [`Icons`](Sources/Icons) | The menu bar icon |
| [`Memory`](Sources/Memory) | Remembers your choices, also for unplugged microphones |
| [`App`](Sources/App) | Wires them together: menu bar, shortcut, opening at login, quitting |
| [`Fakes`](Sources/Fakes) | Pretend devices, for tests and pictures |

When something sounds wrong, the log says what each microphone is doing:

```bash
log stream --predicate 'subsystem == "app.satwa.micout"'
```

Agents build this project: they start with [`CLAUDE.md`](CLAUDE.md). The approved proposal is in
[`docs/framing`](docs/framing/index.html).
