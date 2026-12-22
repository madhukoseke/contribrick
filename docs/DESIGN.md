# Contribrick for iPhone: design

**Build more. Play more.** Your busy days are walls to break. Your quiet days are what lets you break them.

This page says what the iPhone game is, why it works the way it does, and what it will never do. The web game keeps its own classic rules.

## Rest days matter

Most contribution games treat an empty day as a hole. Here it is a charge.

- Every rest day in the wall is a small tile. The ball collects it on the way past.
- Four tiles fill one **pull**. Flick down to `git pull` the ball back toward your paddle.
- A dense graph gives you more to break. A sparse one gives you more control. Both are fun, and nobody is punished for taking a weekend.

## One level, start to finish

1. **Slide to aim, lift to launch.** The thumb can be anywhere on the screen, so it never covers the ball.
2. **Break the wall.** Quiet days take one hit, busier days two, the busiest three, and your best day four. Each hit dims a brick by one shade.
3. **Squash merge.** At about 15% of bricks left, the rest slide together and one hit merges them all. The web game's last three bricks take 16 to 20 seconds to hunt down. Here the ending takes about 2.
4. **One more go.** The result shows in about a second, with one button.

Lift your thumb while the ball is flying and time slows, then pauses. Touch to carry on.

### Pace

Seeded test players measured this on the first wall. `ios/GameCore/Tests/GameCoreTests/EndgameTests.swift` guards it on every change.

| | First version | Now |
|---|---|---|
| Bricks broken in 30 s (of 62) | 9 to 11 | 18 to 19 |
| Median level | 107 to 143 s | about 60 s |
| Longest wait between breaks | 10 to 11 s | 5 s |

Test players never tire and rarely miss. Real thumbs have the last word.

### Why pull is a flick

The first idea was a tap. But lifting your thumb already means "launch" or "pause", so a tap would do two things at once. A quick downward flick is hard to do by accident while steering, and it matches what the ball does. A second-finger tap also works.

## Fair scoring

Points come from a brick's level, 1 to 4, never from the raw number of contributions. Writing a thousand tiny commits earns nothing extra.

## What this game will never do

- Daily streaks that break
- "You haven't committed today" notifications
- Rankings by how busy your graph is
- Rewards for opening pull requests
- Sign-in before the first ball

We found no good evidence that games make people ship more. So this one celebrates work you finished and leaves you alone about the rest.

## How it is built

```
ios/GameCore/   the rules, in plain Swift. No Apple-only frameworks.
ios/App/        what you see, hear and feel
ios/Config/     build settings. Your own team ID goes in a file Git ignores.
```

- **The rules know nothing about the screen.** `GameCore` takes inputs and gives back state and events. The same seed and inputs always replay the same game, on any platform.
- **The renderer is replaceable.** Each frame, it gets a `Frame` and draws it. It cannot change the game.
- **Every device plays the same field,** 720 by 1200 units, so scores compare fairly.
- **Nothing is downloaded or recorded.** Sprites, sounds and music are all made in code when the app starts.

### Open question: SpriteKit

Developers have reported SpriteKit frame drops on iOS 26 (Apple feedback FB22038921), with no confirmed fix. The simulator can't settle it. Run the app with `-speedtest` on a real iPhone and keep dragging for 20 seconds. It draws a full wall, 12 balls and 600 particles.

It must hold 120 fps on a ProMotion iPhone and 60 on others. If it doesn't, the renderer moves to Metal and nothing else changes.

### Changing the rules

If a change alters how games play out:

1. Raise `Rules.version`, so old replays aren't replayed under new rules. Before the first release it stays at 1.
2. Update the fingerprint in the `everyPlatformAgrees` test.
