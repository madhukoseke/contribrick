# Resources

What we learn from, what we use, and what we must not copy. Checked on 2026-12-21.

## Rule of thumb

- **MIT, Zlib, CC0:** fine to use. Keep the notice.
- **GPL, AGPL, or no license:** read it, don't copy it. This covers code, art and sound.
- **Not sure?** Ask in an issue first.

## Projects worth studying

| Project | Look at it for | License |
|---|---|---|
| [tiny-game-tank](https://github.com/tinnguyenhuuletrong/tiny-game-tank) | Deterministic Swift simulation and replays | MIT |
| [isowords](https://github.com/pointfreeco/isowords) | How a shipped game is organized | Custom: **don't copy code** |
| [Sakura-Fly](https://github.com/cl7/Sakura-Fly) | A small, complete SpriteKit app | MIT |
| [juicy-breakout](https://github.com/grapefrukt/juicy-breakout) | Game feel, from the "Juice it or lose it" talk | Zlib |
| [ShaderKit](https://github.com/twostraws/ShaderKit) | SpriteKit shaders | MIT |
| [Cataclysm: DDA](https://github.com/CleverRaven/Cataclysm-DDA) | Content as JSON that anyone can add | Custom: check each file |
| [Space Station 14](https://github.com/space-wizards/space-station-14) | Preview bots and a busy contributor community | Code MIT, check the art |
| [snk](https://github.com/Platane/snk) | An animated graph that people actually put on their profile | None detected: **don't copy code** |
| [Breakout 71](https://breakout.lecaro.me/) | Drafting perks between levels | AGPL: **don't copy code** |

## Tools

| Tool | For |
|---|---|
| Xcode 27.2 | Building, simulators, Instruments |
| [fontTools](https://github.com/fonttools/fonttools) | `build_font.py` makes the pixel fonts for web and iPhone |
| [ffmpeg](https://ffmpeg.org) | Turning simulator recordings into contact sheets |

If `xcode-select -p` points at the Command Line Tools, run this before any `xcodebuild`, `xcrun` or `swift` command:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

## Skills for AI coding agents

Optional. Read a skill before installing it: it is text that steers your agent.

| Skill | For | Version read |
|---|---|---|
| `axiom-games` from [Axiom](https://github.com/CharlesWiltgen/Axiom) | SpriteKit pitfalls | `03db10319167`, MIT |
| [Swift Testing](https://github.com/AvdLee/Swift-Testing-Agent-Skill) | Better tests | `798e9b1a2bca`, MIT |
| Xcode's own skills | iPhone Duo layout, profiling, accessibility | Ships with Xcode |

## Art and sound

Everything so far is drawn or synthesized in code. If we ever need more:

- [Kenney](https://kenney.nl) (CC0)
- [Freesound](https://freesound.org), **CC0 files only**
- [ChipTone](https://sfbgames.itch.io/chiptone) and [Pixelorama](https://orama-interactive.itch.io/pixelorama) for making our own

## Names and logos

- No GitHub logo, no Octocat, and no "GitHub" in the App Store subtitle. [GitHub logo rules](https://github.com/logos)
- No "Git" in the product name. [Git trademark policy](https://git-scm.com/about/trademark), section 2.3
- No "Breakout" in the product name. Atari sells a game by that name.

## Apple's documentation we rely on

- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/): 4.2 (more than a website) and 5.2.2 (permission for third-party data)
- [SpriteKit](https://developer.apple.com/documentation/spritekit)
- [Core Haptics](https://developer.apple.com/documentation/corehaptics)
- [ProMotion refresh rates](https://developer.apple.com/documentation/quartzcore/optimizing-iphone-and-ipad-apps-to-support-promotion-displays)
