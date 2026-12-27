# Friday Night Funkin' - Tune Engine

![Animated-Banner](art/branding/animated-keyart.gif)

<div align="center">

[![Release](https://img.shields.io/github/v/release/SpadeArcade/TuneEngine?logo=github)](https://github.com/SpadeArcade/TuneEngine/releases)
[![New Commits](https://img.shields.io/github/commits-since/SpadeArcade/TuneEngine/latest)](https://github.com/SpadeArcade/TuneEngine/commits)
[![License](https://img.shields.io/github/license/SpadeArcade/TuneEngine)](https://github.com/SpadeArcade/TuneEngine/blob/main/LICENSE)
[![Downloads](https://img.shields.io/github/downloads/SpadeArcade/TuneEngine/total)](https://github.com/SpadeArcade/TuneEngine/releases)
[![Stars](https://img.shields.io/github/stars/SpadeArcade/TuneEngine)](https://github.com/SpadeArcade/TuneEngine/stargazers)
[![Issues](https://img.shields.io/github/issues/SpadeArcade/TuneEngine)](https://github.com/SpadeArcade/TuneEngine/issues)
[![Upstream Discord](https://img.shields.io/discord/860561967383445535?logo=discord&logoColor=white&label=Codename%20Crew%20Discord)](https://discord.gg/Y7hCgb27zm)<br>
[![Windows](https://img.shields.io/badge/Windows-x86%20%7C%20x64-0078D4?labelColor=24292F)](https://github.com/SpadeArcade/TuneEngine/actions)
[![MacOS](https://img.shields.io/badge/macOS-Universal-000000?logo=apple&logoColor=white&labelColor=24292F)](https://github.com/SpadeArcade/TuneEngine/actions)
[![Linux](https://img.shields.io/badge/Linux-x64%20%7C%20ARM64-FCC624?logo=linux&logoColor=white&labelColor=24292F)](https://github.com/SpadeArcade/TuneEngine/actions)

</div>

Tune Engine is a cross platform [Friday Night Funkin'](https://github.com/FunkinCrew/Funkin) engine based on Codename Engine, aimed at simplifying modding through softcoding, extensibility, and ease of use.<br>
Codename Engine is the official successor of the previously well known [Yoshi Engine](https://github.com/CodenameCrew/YoshiCrafterEngine).

The engine uses [HaxeFlixel](https://haxeflixel.com/) and it mainly features:
- A full scripting system with an optimized fork of [Hscript](https://lib.haxe.org/p/hscript/) (its name is [Hscript Improved](https://github.com/CodenameCrew/hscript-improved)).
- Uses forks of popular libraries tailored specifically for the engine for the goal of better optimization.
- Modding system and softcoding is as capable as source coding.
- Focuses heavily on optimization, and encourages its users to also take on optimization practices.
- Many modding tools without changing the core gameplay and the base to mod on.
- Allows modularity using addons and mods that apply on top of the core mod.
- Advanced editors which allows for possibly better experience and easiness when creating the mod.
- Advanced 3D rendering system.
- Much more can be read [HERE](FEATURES.md).

> [!NOTE]
> Please keep in mind that, despite these differences, we do not consider our engine to be any better or worse than the others (engine wars are straight up immature and stupid!!).

---

> [!CAUTION]
> Codename Engine's **source code** is licensed under the [Apache 2.0 license](LICENSE):
> Tune Engine is a community fork of [Codename Engine](https://github.com/CodenameCrew/CodenameEngine). Codename Crew and the upstream contributors retain credit for their original work; see [NOTICE](NOTICE).
> You're free to use and modify it, **as long as you keep the license, copyright notices, and give proper credit** when redistributing (see [NOTICE](NOTICE)).<br>
> We love open source, and we love proper credit for our hard work!
>
> **Note:** *Friday Night Funkin'* assets and trademarks remain the property of *The Funkin' Crew Inc.* (All Rights Reserved). Codename Engine's original branding and artwork are excluded from Apache 2.0.

> [!WARNING]
> For Tune Engine help, report issues in the [Tune Engine repository](https://github.com/SpadeArcade/TuneEngine/issues).<br>
> See [mod compatibility](mods/readme.txt), [features](FEATURES.md), and the [build guide](building/README.md).

> [!TIP]
> Want to stay updated with this project?<br>
> Check out our [patch notes](PATCHNOTES.md)!

---

<img width="1080" height="146" alt="immagine" src="art/branding/logo.png" />

<br><br>

<img width="1280" height="720" alt="immagine" src="art/screenshots/mods-switcher.png" />
<img width="1280" height="720" alt="immagine" src="art/screenshots/editors-switcher.png" />
<img width="1280" height="720" alt="immagine" src="art/screenshots/charter.png" />
<img width="1280" height="720" alt="immagine" src="art/screenshots/options.png" />
<img width="1280" height="720" alt="immagine" src="art/screenshots/softcoded-options.png" />
<img width="1280" height="720" alt="immagine" src="art/screenshots/credits.png" />
<img width="1280" height="720" alt="immagine" src="art/screenshots/imgui.png" />
<img width="1280" height="720" alt="immagine" src="art/screenshots/gameplay.png" />
<img width="1280" height="720" alt="immagine" src="art/screenshots/gameover.png" />

---

> [!NOTE]
> Current CI test targets are **Windows x86 and x64**, **macOS Universal**, **Linux x64 and ARM64**, plus an **experimental Android debug APK**.<br>
> Release availability is listed on the [Tune Engine releases page](https://github.com/SpadeArcade/TuneEngine/releases).

<details>
  <summary><h2>How to download</h2></summary>

  - Available releases are listed on [GitHub Releases](https://github.com/SpadeArcade/TuneEngine/releases).
  - CI test builds, when available, are published in the [Actions](https://github.com/SpadeArcade/TuneEngine/actions) tab.
</details>

<details>
  <summary><h2>How to mod</h2></summary>

  Start with Tune Engine's [mod compatibility notes](mods/readme.txt) and [engine features](FEATURES.md). For help, use the [Tune Engine issue tracker](https://github.com/SpadeArcade/TuneEngine/issues).
</details>

<details>
  <summary><h2>How to setup and build the engine and its documentation</h2></summary>

  Check out our guide [HERE](building/README.md)
</details>

<details>
  <summary><h2>Credits</h2></summary>

  - All main Credits can be seen inside the Engine and specifically [HERE](https://github.com/CodenameCrew/CodenameEngine/graphs/contributors?all=1)
  - Credits to MaybeMaru for [flixel-animate](https://github.com/MaybeMaru/flixel-animate) (Animate Atlas support)
  - Credits to Smokey555 for the backup Animate Atlas to spritesheet code
  - Credits to MAJigsaw77 for [hxvlc](https://github.com/MAJigsaw77/hxvlc) (video cutscene/mp4 support) and [hxdiscord_rpc](https://github.com/MAJigsaw77/hxdiscord_rpc) (discord rpc integration)
  - Credits to [Ninjamuffin99](https://github.com/ninjamuffin99) and the [Funkin Crew](https://github.com/FunkinCrew) for the base game Friday Night Funkin'
</details>
