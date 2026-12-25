# Cozy Timer

A cozy focus timer for Windows, with rain, a sleepy cat and your lofi playlist. It is one small file, with nothing to install.

![Cozy Timer during focus, during a break and in the snow](screenshot.png)

## How to use it

1. Download `Cozy Timer.cmd`.
2. Double-click it. The timer appears in the corner of your screen.
3. Press **Start**.

A black window may flash for a moment when it starts. Windows may also warn you because the file was downloaded. You can right-click the file and choose **Edit** to read all of the code first.

## What it does

- **Focus and breaks:** 25 minutes of focus, then a 5-minute break. After four rounds you get a 15-minute break. You can change all three.
- **Three views:** rain, snow, or a clear night with fireflies. The sky turns into a sunset on breaks.
- **Rain sound:** made by the timer itself, with its own volume.
- **Spotify:** opens a lofi playlist when you press Start. Paste a link to use your own.
- **Small mode:** shrinks to a tiny bar that stays on top of your other windows.
- **Focus time:** shows how long you focused today.

## The buttons

| Button | What it does |
| --- | --- |
| Start / Pause | Run or pause the timer |
| Round arrow | Start this timer again |
| Triangle with a line | Skip to the next part |
| Cloud | Rain sound on or off |
| Moon | Change the view |
| Music note | Spotify playlist, play, pause and next |
| Sliders | Change the times and the rain volume |
| X and - | Close, or switch to small mode |

Drag the window anywhere to move it.

## Good to know

- You need Spotify, or a browser signed in to it, for the music. The timer works fine without it.
- Spotify may open the playlist without playing it. Press play there the first time.
- Play, pause and next work like the media keys on a keyboard, so they may control another player if one is active.
- The moving view uses some computer power. Small mode uses much less.

## Open it when Windows starts

Press **Windows + R**, type `shell:startup`, press Enter, and copy the file into the folder that opens.

## Where your data is saved

Your settings and focus time stay on your computer, in `%APPDATA%\CozyTimer`. To remove the timer completely, delete that folder and `Cozy Timer.cmd`.

## Built with

PowerShell and WPF, which are already part of Windows 10 and 11.

This project is not made by or connected to Spotify.
