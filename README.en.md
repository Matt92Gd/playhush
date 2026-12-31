<p align="center">
  <img src="docs/icona.png" width="96" alt="PlayHush icon">
</p>

<h1 align="center">PlayHush</h1>

<p align="center">
  <strong>Start a game and the rest goes quiet. Close it and everything goes back to how it was.</strong><br>
  It keeps processor and video memory free for the game, and tells you which PC settings are costing you FPS. With measurements, so you can see whether it really helps.
</p>

<p align="center">
  <a href="https://github.com/Matt92Gd/playhush/releases/latest"><img src="https://img.shields.io/github/v/release/Matt92Gd/playhush?style=flat-square&label=version&cacheSeconds=300" alt="Latest version"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011-0ea5e9?style=flat-square" alt="Windows 10 and 11">
  <img src="https://img.shields.io/badge/Administrator-not%20needed-10b981?style=flat-square" alt="No administrator rights needed">
  <a href="https://github.com/Matt92Gd/playhush/actions/workflows/controlli.yml"><img src="https://img.shields.io/github/actions/workflow/status/Matt92Gd/playhush/controlli.yml?style=flat-square&label=tests&cacheSeconds=300" alt="Automated test results"></a>
</p>

<p align="center"><a href="README.md">Italiano</a> · <b>English</b></p>

---

## 🎯 What it is for

**PlayHush devotes your PC to the game, on its own, every time you play.** Browsers, video conversions, syncs and AI models use the same processor and memory as the game. PlayHush moves them to the background while you play, then gives you back your PC as you left it.

1. **You start the game:** it recognizes it, frees processor and video memory, and closes the programs you chose.
2. **You play:** it stays on guard. If something gets heavy halfway through, it is held back within seconds.
3. **You close the game:** it reopens the programs, puts everything back as it was and shows you how the session went.

**Why use it**

- **Just play:** no programs to close before and reopen after.
- **Protected performance:** the game keeps its FPS even when your PC has other work to do. In the measurements, with two video conversions running, it went from 53.6 to 77.7 FPS: almost the same as on an idle PC.
- **Finds the FPS you are already losing:** a forgotten limit, a screen left at 60 Hz, RAM running below its speed.
- **Know what holds your games back:** at the end of a session you see FPS, hitches and one suggestion on what to change.
- **Everything goes back as it was:** even if the power goes out halfway through.

**How many FPS to expect.** The busier your PC is, the more you feel the difference. On an idle PC the FPS are already what your graphics card can give, and PlayHush stays on guard to keep them. [Here are all the measurements](#-how-much-it-really-helps).

**Three things to know before you trust it**

- **What has been measured:** one PC and one game so far. On an idle PC the difference is zero. On a busy PC the core limit brought average FPS back from 53.6 to 77.7. Priority alone did nothing.
- **What has not been measured yet:** the suggested FPS limit and the choice of cores read from Windows. They are there, but with no numbers to back them yet.
- **What it does not do:** it never opens or changes the game's process and puts no DLL inside it. It does not ask for administrator rights, except one optional step to measure FPS. It does not raise the game's priority and does not touch Windows timers or memory. It does not change the graphics card's voltages or frequencies. In the Windows registry it writes only the entry needed to uninstall it.

## 🆕 What's new

**In 6.6:**

- **Experimental, which cores:** whatever gets in the way of the game goes to the efficiency cores (hybrid Intel) or to the ones without the extra cache (dual-CCD AMD X3D), as read from Windows. If the answer is not clear, the old method stays. Not yet tested on those processors.
- **PCGamingWiki:** in a session's details, a button looks the game up on that site. Nothing is sent unless you click it.
- **Silent updates:** if PlayHush is updated while it is open, it closes, updates and starts again by itself. If you are playing, it waits for the next start.

**Since 6.5:**

- **Pace:** the report shows the range the FPS stayed in for 8 seconds out of 10. If a game's pace keeps changing a lot with G-Sync for two sessions in a row, it suggests an FPS limit the game held almost all the time. It's a suggestion: PlayHush never writes it anywhere.

**Since 6.4:**

- **Committed memory:** RAM and page file can run out together even with some RAM still free, and then programs close on their own. The PC check tells you whether Windows reported it in the last 7 days and what was holding the most. During a session it warns you when it's about to happen.
- **Per-game FPS limits:** if the limit sits in that game's NVIDIA or RivaTuner profile, the report recognizes it and says where to remove it. It only reads them.
- **GPU scheduling (HAGS):** mentioned only when it matters, that is if it's off on a card with NVIDIA Frame Generation, or if a session filled the video memory of a card with up to 8 GB.
- **Stutters with no clear cause:** the report names, once per game, the open programs that can draw over the game. It's a hunch to test, not a diagnosis.

**Since 6.3:**

- **A more useful tray menu:** right-click the icon to see the current game with its FPS, open your last session or the PC check, and change mode.
- **One-hour pause:** then PlayHush resumes on its own. Or it stays paused until you resume it.
- **PC stability:** the PC check tells you whether Windows recorded graphics driver crashes, blue screens, hardware errors or sudden shutdowns in the last 7 days. Handy before and after an overclock.
- **Two more warnings:** a program that keeps emptying the memory, and a Windows update waiting for a restart.

<p align="center"><img src="docs/en/menu.png" alt="Tray menu: current game with its FPS, Open, Last session, PC check, Mode, Pause, Not a game, Quit"></p>

**Since 6.2:**

- **Games recognized sooner:** as soon as something starts from a game folder, it checks every second instead of every 10.
- **Two hitches fixed:** the one while measuring FPS and the one after closing Docker.
- **Drives:** it warns if the NVIDIA driver writes too much to your SSD, and tells you if a USB drive disconnected and came back on its own.

**Since 6.1:** a program that grabs the processor while you play is held back within seconds, instead of about 30.

**Since 6.0:**

- **Installs like any other program:** Start menu, uninstall from Windows settings, no administrator rights. Or use it without installing.
- **Welcome guide:** three short screens to see what it does and choose what it may do.
- **FPS with no setup:** Intel's PresentMon is included, and the Windows permission takes one button.
- **English and Italian:** window, notifications, suggestions and log. Switch any time in Settings.
- **Simple updates:** open the new file and it updates the installed one. Settings and sessions are kept.

<p align="center"><img src="docs/en/guida.png" width="80%" alt="First screen of the welcome guide, with the language choice and the Install button"></p>

## 📸 Preview

<p align="center"><img src="docs/en/panoramica.png" width="100%" alt="Overview during a session: graphics card, video memory, processor, RAM, the changes made and the measured FPS"></p>

| Programs | Sessions | NVIDIA suggestions |
| :---: | :---: | :---: |
| <img src="docs/en/programmi.png" alt="List of programs with a choice of what to do while you play"> | <img src="docs/en/partite.png" alt="Comparison with and without changes, and session history"> | <img src="docs/en/consigli.png" alt="PC check: NVIDIA Control Panel suggestions with a confirmation before applying them"> |
| You decide for each one | With and without, compared | How it is, how it should be, why |

<p align="center"><sub>Games, programs and numbers in the pictures are made up: they are not promised results.</sub></p>

## 📥 Quick install

1. Download **`PlayHush.exe`** from the [latest release](https://github.com/Matt92Gd/playhush/releases/latest) and open it.
2. Press **Install** and follow the three steps of the guide. You'll find it in the Start menu.
3. Turn on **Start with Windows**. From then on it stays next to the clock and starts on its own when you play.

**Without installing:** choose *Use without installing*. It's a single file and works the same way.

**To update:** download the new file and open it; it does the rest. Settings and sessions are kept.

**To remove it:** Windows Settings → Apps → Installed apps → PlayHush → Uninstall. It asks whether to delete settings and history too. If you use it without installing: turn off **Start with Windows**, right-click the icon → **Quit**, then delete the file.

> [!NOTE]
> - **You need:** an up-to-date Windows 10 or 11. Nothing else to install, and no administrator rights.
> - **Windows warning:** the file has no paid digital signature, so SmartScreen may flag it. Compare the SHA-256 code on the release page, or [build it yourself from the code](#-development-and-tests).
> - **Where the file comes from:** GitHub builds it from the public code. With the [GitHub CLI](https://cli.github.com/) you can check it: `gh attestation verify PlayHush.exe --repo Matt92Gd/playhush`
> - **NVIDIA card:** recommended. With other cards the changes to processor, RAM and programs still work, but not the graphics card readings and checks.

## ✨ Main features

**Keeps processor and memory free for the game**
- **Few cores for the greedy ones:** if the processor is busy, heavy programs run only on the last 2 cores while you play, then get them all back. This is the processor change that made the difference in the measurements.
- **Video memory:** if you use AI on your PC, it removes Ollama and ComfyUI models. After two sessions it knows the game and removes only the ones that don't fit.
- **Background programs:** they go after the game, without being closed. This helps when the processor is contended; on its own it doesn't raise the FPS. Audio, voice chat, peripherals, launchers, VPNs, anti-cheat and Windows are never touched.
- **Your choice:** for each program you decide whether it goes after the game, stays as it is, or closes and reopens.
- **Closes what you don't need**, if you turn it on: programs with an open window quit and come back after the session. Never by force: anything with unsaved work, a download or a job in progress stays open. Browsers reopen their tabs, except incognito windows.
- **RAM:** frees the RAM that programs of your choice hold without using.

**Finds lost performance** (PC check page: nothing changes on its own, you decide)
- **NVIDIA Control Panel suggestions:** for each setting the current value, the suggested one and the reason. You pick the goal: maximum FPS, balanced or quality. **Apply** shows what changes, waits for confirmation and saves the previous values; **Undo changes** puts them back.
- **Display:** low refresh rate, a forgotten FPS limit in RivaTuner or the NVIDIA Control Panel, G-Sync on but bypassed by the game, MPO off.
- **USB drives:** warns if the drive with your games disconnected or gave errors in the last 7 days, and says if it came back on its own within seconds.
- **NVIDIA driver writes:** warns if the driver writes GB per hour to your SSD instead of the usual MB, whatever its version.
- **Stability:** reads graphics driver crashes, blue screens, hardware errors and sudden shutdowns of the last 7 days from the Windows event log. Only when you open the page.
- **Committed memory:** warns if RAM and page file together are almost used up, now or in the last 7 days.
- **Rest of the PC:** RAM without EXPO or XMP, Resizable BAR off, card in a slow slot, full drives.

**Checks the graphics card**
- **MSI Afterburner profile:** at every session it checks that your profile, for example an undervolt, is really applied: power, memory and the curve point by point.
- **Power:** it notices if the limit was left low by mistake.

**Puts everything back and measures**
- **Survives a power cut:** it writes to disk what it's about to change before doing it. If the power goes, it fixes things at the next start.
- **Measured FPS:** average, 1% low and stutters, frame by frame.
- **Pace:** the range the FPS stayed in for 8 seconds out of 10, and a suggested limit if the pace changes too much.
- **What held it back:** after the session it says whether it was the graphics card, the processor, video memory or an FPS limit, with a single tip.
- **Before and after:** write down what you changed, play again, and it compares. If the difference is too small, it says so.
- **Generated frames:** separates real FPS from Frame Generation ones, in games that use NVIDIA Reflex.
- **With and without:** in *Alternate* mode it steps in every other session, then compares. If there's no difference, it says so.

## 📊 How much it really helps

Measured with PresentMon on a single PC (Ryzen 7 7800X3D, RTX 4070 SUPER, 1440p) and a single game, BeamNG.drive, in the same scene. Samples of a few seconds: an indication, not a promise.

| Situation | Average FPS | 1% low |
| :--- | ---: | ---: |
| Idle PC, program off | 78.2 | 69.8 |
| Idle PC, program on | 78.2 | 70.5 |
| Two video conversions alongside the game | 53.6 | 49.1 |
| The same, with lower priority only | 53.5 | 48.8 |
| **The same, on 2 cores** | **77.7** | 63.8 |
| An AI model answering while you play | 63.9 | 5.3 |
| **AI model removed from video memory** | **78.1** | 70.9 |

- **Idle PC:** no difference, as it should be.
- **Priority alone:** it didn't help in this test. That's why the core limit exists.
- **The price:** the video conversion is much slower while you play.
- **FPS limit:** on the same PC an old RivaTuner limit kept a light map at 120 FPS instead of 207. Finding it is worth more than any optimization.

Measurements on long sessions and other PCs are still missing. If you run the comparison on yours, that's the result that counts.

## 🧭 How it works

**Recognizing a game.** It looks at how much each program uses the 3D part of the graphics card. In a game folder (it finds Steam, Epic and Xbox by itself) 10% is enough, and when a program starts from there it checks every second for two minutes. An unknown program must exceed 35% for three readings in a row. If it gets it wrong, press **Not a game**.

**Giving the game priority.** It lowers your background programs by one step: they work as usual until the game needs the processor, then the game goes first.

**Limiting the greedy ones.** If the processor is at least 50% busy, a program using more than half a thread for two readings in a row (every 2 seconds, or every second once something looks busy) drops to the last step and stays on the last 2 cores. When it calms down, or when you close the game, it goes back to how it was. The game always keeps at least 4 cores: with fewer than 6 cores, or more than 63 threads, the limit isn't used.

**Anti-cheat.** It doesn't open or modify the game's process: it reads name, path and timings from Windows lists. The only exception is a program already slowed down that turns out to be a game: it gives back what it took. This is no guarantee against every anti-cheat, but it's the most cautious choice.

**NVIDIA settings.** It writes only the global ones in the list, only after **Apply** and your confirmation: never DLSS, never game profiles, never during a session. The previous values stay in `nvidia-prima.json` until you press **Undo changes**.

**What it deliberately doesn't do.** No standby memory cleaning, system timers, cores assigned to the game, high priority for the game or disabled Windows protections. They're popular tricks, but without a measurement showing a benefit they can also make things worse.

### Measuring FPS

The program that measures them, Intel's [PresentMon](https://github.com/GameTechDev/PresentMon), is included. Windows asks for a permission to read frames:

1. Press **Give permission**, in the welcome guide or in **PC check**, and answer **Yes** to Windows.
2. Restart the PC. You won't have to do it again.

The button does one thing: it adds your user to the Windows group “Performance Log Users”. It's the only moment administrator rights are needed, and everything else works without it.

## 📝 Settings

The common choices are in **Settings**. For the others: **Settings** → **Open config.json**, edit, save and press **Reload**. Every entry is optional, and if you get one wrong the program tells you which. Entry names are in Italian; the most useful ones:

| Entry | What it does | Default |
| :--- | :--- | :--- |
| `lingua` | language: `it` or `en` | the Windows one |
| `modo` | `attiva` (active), `osserva` (only measures) or `alterna` (every other session) | `attiva` |
| `cartelleGiochi` | other folders with your games, for example `"D:\\Games\\*"` | empty |
| `escludi` | programs never to treat as games | empty |
| `titoli` | readable names, for example `["emulator=Name of the game"]` | empty |
| `chiudiProgrammi` | programs to close while you play and reopen afterwards | empty |
| `contenitoriDocker` | containers to stop and then restart | empty |
| `comfyui.azione` | `libera` (free the memory), `chiudi` (free the memory, then ask it to close, never by force: it stays open if it has no window; also needs `comfyui.percorso`) or `niente` (nothing) | `libera` |
| `alleggerisciRam` | programs whose idle RAM is moved to disk, without closing them | empty |
| `potenza.attivitaAfterburner` | scheduled task that starts MSI Afterburner: restarted if the profile was lost | empty |
| `attesaRipristino` | seconds to wait after the game closes | `60` |

The full list is in the [Italian README](README.md#-configurazione).

## 🔒 Data and privacy

- **Nothing leaves your PC on its own:** no account, no statistics sent. It talks only to Ollama and ComfyUI, if you use them, at the local addresses in the settings.
- **One link to the internet, and only when you click it:** in a session's details, "Look the game up on PCGamingWiki" opens that site in your browser. Only the game's name reaches the site. If you never click it, nothing is sent.
- **Where the data is:** in `%LOCALAPPDATA%\PlayHush`: settings, log and `partite.csv`, which also opens in Excel.
- **If you remove it:** settings and sessions stay unless you choose to delete them.

## 🔧 Development and tests

The program is built with the compiler already in Windows, without installing anything:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\compila.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\prove.ps1
```

Code and comments are in Italian. The English texts are all in [`src/Inglese.txt`](src/Inglese.txt), one per line: corrections are welcome.

## 📄 License

[MIT](LICENSE): you can use, modify and redistribute the code, keeping the license notice. The program is provided as is, without warranty.

PresentMon is by Intel Corporation, included unmodified with its [MIT license](terzi/PresentMon-LICENSE.txt).

Independent project, not affiliated with Microsoft, NVIDIA, MSI, Intel, Ollama, ComfyUI or Docker. Trademarks belong to their respective owners.
