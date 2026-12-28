# Contribrick for iPhone: design

**Build more. Play more.** Your busy days are walls to break. Your quiet days are what lets you break them.

This page says what the iPhone game is, why it works the way it does, and what it will never do. The web game keeps its own classic rules.

## Rest days matter

Most contribution games treat an empty day as a hole. Here it is a charge.

- Every rest day in the wall is a small tile. The ball collects it on the way past.
- Four tiles fill one **pull**. Flick down to `git pull` the ball back toward your paddle.
- A dense graph gives you more to break. A sparse one gives you more control. Both are fun, and nobody is punished for taking a weekend.

## The first minute

- **The first launch says hello** and offers one practice wall, with a way to skip it. Everything else appears after that. Version 1.0 opened straight into a game, which left new players wondering where they were.
- **The first game says the daily try is safe,** and **Home** is in plain sight until the ball leaves.
- **The first result offers what comes next:** the Daily Challenge, or your GitHub graph. It shows once.
- **Home explains itself.** A paddle and a ball under the day's wall say what kind of game this is. The drawing holds still with Reduce Motion, in Low Power Mode and behind other screens.
- **One mint button.** It is always the next thing to play or share.
- **How to play** holds the rules on one page. There is no tour.

Pixel fonts are for titles and buttons, at multiples of 8. Smaller text on Home uses the system font and grows with the iPhone's text size.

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

## The Daily Board

One wall a day, the same for everyone. It changes at midnight UTC, and board 1 was 1 December 2026.

- **One scored try.** It starts when the first ball leaves the paddle, so looking is free. Pause, close the app or fall asleep, and it waits for you, even past midnight. After about a week, the app lets go of a try nobody came back to.
- **Then play for fun.** After the scored try, and on every older board, you can play as often as you like.
- **Something to share.** The result is a picture that makes sense to someone who has never seen the game: date, stars, points, time, and the run drawn like a contribution graph, one square for every five seconds. Stars or a broken heart show how it ended from across the room, and a paddle, a ball and some bricks show what kind of game it is. Those bricks are not the day's wall. A short message with the App Store link goes with it. **Copy text** gives the same run in emoji, for chats where text works better. Both show how your run went and nothing about the wall. The picture is made on the phone.
- **No streak.** Nothing counts the days you missed, and past boards never point them out. The app shows dates, not board numbers, because "#26" on your first day looks like 25 missed ones. Only the shared message and text have the number, so friends can tell they played the same wall.

The copied text:

```
Contribrick Daily #22
⭐⭐⭐ 12,480 in 1:02
⬛🟩🟨🟩🟥🟩🟩
⬛🟪
https://apps.apple.com/app/contribrick/id6850547613
```

🟩 bricks broken, 🟨 the best day, if you dug it out before the merge did, 🟥 a lost ball, 🟪 the squash merge, ⬛ nothing broken.

### Where the walls come from

Twelve shapes, each a way a quarter can go: Release week, Friday deploy, Side project, Merge conflict and so on. Every shape comes up once before any repeats. The phone makes the wall itself from the day's number, so there is no server and it works offline.

Each wall is evened out to 46 to 64 bricks and 78 to 100 hits. At least five weeks start with a one-hit brick, so something breaks right away. Luck is shared too: everyone gets the same power-ups from the same bricks. That made a few days silly, such as one where nearly everybody won in ten seconds. So ten computer players tried every day in advance, and `DailyLuck.swift` holds the first luck seed that gave a quick start and a fair game of about a minute. It covers three years.

**Walls that are already out must never change,** because people have shared scores on them. The `boardsNeverChange` test guards that.

## Your own graph

Sign in with GitHub, if you like, and your contribution graph becomes walls: one for every quarter, and one made of each year's 13 best weeks.

- **Always optional.** The first ball, the first wall and every daily board work without it.
- **A quiet quarter is left out,** with no comment. A wall needs at least 8 bricks. A year with no full quarter can still have a wall of its best weeks.
- **Days that haven't happened are gaps,** not rest days, so they never charge a pull.
- **The graph stays on the phone,** so the walls work offline. It is read again when you open the screen, at most once an hour.

It uses GitHub's own API through the [device flow](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps#device-flow): the app shows a code, and you enter it on github.com. That needs no server and no secret, and it asks for no scopes, so it can only read public information. The web game uses a service that scrapes GitHub instead. App Review guideline 5.2.2 asks for permission to use a third-party service, so the app doesn't.

Each token works for eight hours. After that the app swaps it for a new one by itself, so you stay signed in unless you stay away for six months.

The app is registered on GitHub with the client ID in `ios/Config/Base.xcconfig`. The ID is public. Without one, the app hides everything about GitHub.

From version 1.1, the app keeps the most stars earned on each of these walls in a file of its own. Older scores have points but no stars, because points alone don't prove a wall was cleared. Signing out deletes the stars.

## My scores

Your ten best games, on any wall, plus your best on each one. They are only ever yours, and they never leave the phone.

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
                GitHubGraph, next to them, reads your graph. Only it goes online.
ios/App/        what you see, hear and feel
ios/Config/     build settings. Your own team ID goes in a file Git ignores.
```

- **The rules know nothing about the screen.** `GameCore` takes inputs and gives back state and events. The same seed and inputs always replay the same game, on any platform.
- **The renderer is replaceable.** Each frame, it gets a `Frame` and draws it. It cannot change the game.
- **Every device plays the same field,** 720 by 1200 units, so scores compare fairly.
- **iPhone only, for now.** An update can add iPad, but Apple does not let a released app drop a device type. iPads can still run the iPhone app.
- **No art or sound files.** Sprites, sounds and music are all made in code when the app starts.
- **Your results stay on your phone.** Scores live in files there and are never sent anywhere. The app goes online only if you sign in with GitHub, and then it talks only to GitHub.

### Is SpriteKit fast enough?

Developers have reported SpriteKit frame drops on iOS 26 (Apple feedback FB22038921), with no confirmed fix. The simulator can't settle it. Run the app with `-speedtest` on a real iPhone and keep dragging for 20 seconds. It draws a full wall, 12 balls and 600 particles.

It must hold 120 fps on a ProMotion iPhone and 60 on others. If it doesn't, the renderer moves to Metal and nothing else changes.

On an iPhone 13 Pro with iOS 27.3 it passed on December 22, 2026: 120 fps on average, and none of 2,400 frames late. No 60 Hz iPhone has been tried yet.

### Changing the rules

If a change alters how games play out:

1. Raise `Rules.version`, so old replays aren't replayed under new rules. Version 1.0 of the app uses 1.
2. Update the fingerprint in the `everyPlatformAgrees` test.
3. If daily boards are no longer a fair game of about a minute, add luck for days that are not out yet. The note in `DailyLuck.swift` says how. Leave past days alone.
