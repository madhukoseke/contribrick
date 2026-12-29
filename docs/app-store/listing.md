# App Store listing

What App Store Connect says about version 1.1 (build 4): [Contribrick on the App Store](https://apps.apple.com/app/contribrick/id6850547613). It was submitted on December 27, 2026 with [these notes](#notes-for-app-review) and a screen recording, and approved and released the same day. If you change something here, change it there too. [Releasing](../RELEASING.md) has the steps for the next build.

## Text

**Name** (30 characters at most)

```
Contribrick
```

**Subtitle** (30)

```
A daily brick breaker
```

**Promotional text** (170, can be changed any time without a review)

```
One wall a day, the same for everyone. Break it, share your run, and come back tomorrow. Or don't. There is no streak to lose.
```

**Keywords** (100, separated by commas)

```
arcade,paddle,ball,retro,pixel,developer,coder,programmer,offline,casual,wall,neon,puzzle,quick
```

**Description** (4,000)

```
Your busy days are walls to break. Your quiet days help you break them.

Contribrick is a brick breaker built from the shape of a developer's working life. Every wall looks like a season of work: Release week, Friday deploy, Merge conflict, Long weekend. Busy days are tough bricks. Rest days charge your best move.

PULL THE BALL BACK
Collect rest days to fill your pull. Then flick down and the ball comes back to your paddle. Taking a weekend off has never been so useful.

ONE WALL A DAY
Everyone gets the same wall and the same luck, and a new one arrives every day. Your first try is the one that counts. After that, play it for fun as often as you like.

PLAY YOUR OWN GRAPH
Sign in with GitHub, if you like, and every quarter of your contribution graph becomes a wall. It only reads what is already public.

SHARE YOUR RUN
Your result becomes a picture with your stars, your score and a small grid of colored squares that shows how the run went, without giving away the wall. Send it to a friend and see if they can beat it.

NO CHASING THE LAST BRICK
When only a few bricks are left, they slide together so one hit can finish the job. A game takes about a minute.

MADE FOR ONE THUMB
Slide to aim. Lift to launch. Lift again and the game waits for you.

GOOD COMPANY
- Four power-ups, from multiball to a fireball
- Every past board, open to play any time
- Your ten best games, kept on your phone
- Works offline
- No ads, no tracking, no account needed
- No streaks and no nagging notifications

Build more. Play more.
```

**What's new** (for version 1.2, build 5, not submitted yet)

```
A small update that tidies things up.

- Easier to read: the GitHub screen now uses clearer text that follows your text size setting.
- Need help? How to play now has a link to report a problem, and shows your app version.
- With Reduce Motion on, the stars on the result screen no longer bounce.
- Unfinished daily runs are now kept for about a week, which keeps saving quick.

The game plays the same, and your scores are still there.
```

**What's new** (for version 1.1, live now. Apple doesn't allow edits to this after release)

```
Share your daily result as a picture.

- Your result is now a card with your stars, score, time and run. Send it to a friend and see if they can beat it. You can still copy it as text.
- The new home screen puts today's wall and the Play button first.
- Stuck on a rule? How to play explains everything on one page.
- Boards now show their date instead of a number.
- First wall is now called Practice.

The game plays the same, and your scores and any game in progress are still there.
```

## Details

| Field | Value |
|---|---|
| Primary category | Games, with Action and Casual |
| Support URL | https://github.com/madhukoseke/contribrick/issues |
| Marketing URL (optional) | https://madhukoseke.github.io/contribrick/ |
| Privacy policy URL | https://madhukoseke.github.io/contribrick/privacy.html |
| Copyright | 2026 Madhu Koseke |
| Version | 1.1 |

**For the next version:** change the Marketing URL to https://github.com/madhukoseke. The App Store shows it as the Developer Website, and App Store Connect locks it once a version is released.

## Screenshots

Taken by `ios/screenshots.sh` on an iPhone 18 Pro simulator at 1206 by 2622, with the game playing itself. Upload them in this order. The first three matter most, because they show in search results.

1. `1-gameplay.png`
2. `2-daily-board.png`
3. `3-last-bricks.png`
4. `4-result.png`
5. `5-share-card.png`
6. `6-past-boards.png`

These are the ones on the store for version 1.1.

## Answers given to Apple

The account holder confirmed these for version 1.0. Check them again if the app changes.

**App privacy:** Data Not Collected. The app has no ads or analytics, and scores stay on the phone. If someone signs in with GitHub, their graph goes from GitHub to their phone and never to us.

**Age rating:** No or None to everything. There is no violence, gambling, chat, user content, location sharing, dating or web browser. The privacy policy link opens in Safari.

**Export compliance:** already answered in `ios/Config/Info.plist`. The app uses no encryption of its own.

**Content rights:** the app has the rights it needs to third-party content.

**EU trader status:** declared by the account holder in App Store Connect. Traders must show an address, phone number and email on the store page.

**Price:** free, with no in-app purchases. The store page shows the price itself, so the description does not repeat it.

**Countries:** 174, which is everywhere except mainland China, plus any countries Apple adds later. Apple asks for extra declarations and paperwork in mainland China.

**Mac and Apple Vision Pro:** not offered on either, because the app has not been tested there.

**Release:** manual. After Apple approves a version, it stays off the store until someone releases it in App Store Connect.

## Notes for App Review

This is the text for version 1.2. It goes in the **Notes** field, which holds 4,000 bytes. It starts with what changed, then answers the seven questions Apple asked about 1.0 on December 22, 2026 (Guideline 2.1, Information Needed), in the same order. If Apple asks again, it is also the reply.

The recording doesn't carry over to a new version, so attach one each time. Make it on a real iPhone with the latest iOS and the build you submit, and start with opening the app. Make part 1 of the text match what the video shows, including the iPhone and iOS version. Record it again if sign-in or the main screens change. GitHub's approval page shows your IP address and location, so cover those two lines with `ios/review-video.sh` before you send it.

There is no test account. GitHub allows one free account per person and doesn't let people share a login, so don't make a second one for Apple.

```
NEW IN 1.2
A small update: a Report a problem link and the app version in How to play, clearer text on the GitHub screen, and result stars that respect Reduce Motion. Unfinished daily runs are kept for about a week. The game rules and GitHub sign-in are the same as in 1.1.

1. SCREEN RECORDING
The attached video was recorded on an iPhone 13 Pro running iOS 27.3.1, with the submitted build. It starts with opening the app. The day's scored run was already used, so it shows today's daily board with Play for fun, then signing in with GitHub, playing a wall made from a contribution graph, signing out, and the picture of the scored result. Two lines on GitHub's page are covered because they showed the developer's IP address.

The app does not create accounts, so there is no registration or account deletion. Signing in with GitHub is optional. Signing out deletes the GitHub token and the contribution graph from the iPhone. Players can also remove Contribrick on GitHub under Settings, Applications. The app has no user-generated content, chat or paid content.

2. PURPOSE AND AUDIENCE
Contribrick is a one-thumb brick breaker. A game takes about a minute. It is for people who like short arcade games, especially software developers.

GitHub shows a person's work as a grid of colored squares, one for each day. Contribrick builds walls from that shape: busy days are tougher bricks, and rest days charge a move that pulls the ball back. There is one new wall a day, the same for everyone. GitHub users can also play walls made from their own graph.

3. HOW TO USE IT
No account, network connection or sample file is needed to play.
- First launch: the home screen says hello. Tap Play for a practice wall, or Skip intro to go to the daily board.
- Controls: slide a thumb to move the paddle and lift it to launch the ball. While the ball is moving and a pull is ready, flick down to pull the ball back.
- Daily Challenge: tap Play on the home screen. The first run each day is scored. After that, tap Play for fun.
- Sharing: after the scored run, tap Share result to see the picture. Share opens the iOS share sheet. Copy text copies a text version.
- Photos: only if the player picks Save Image in the share sheet, iOS asks to add the picture to Photos. The app can't read the photo library.
- Practice, Past boards, My scores and How to play open from the home screen. Report a problem, in How to play, opens our GitHub support page in Safari.
- GitHub graph (optional): tap Play your GitHub graph, Sign in, then Open GitHub. Paste the code, which the app has already copied, and approve. Each quarter of the graph becomes a wall. Tap one to play. To sign out, tap the "..." button at the top right, then Sign out.

Any GitHub account works. We can't supply a demo login because GitHub's terms do not allow one login to be shared by several people. An account with little activity may show "Not enough green for a wall yet", so the video shows this feature from start to finish.

4. EXTERNAL SERVICES
GitHub is the only one, and the app contacts it only if the player chooses to sign in. It uses github.com to sign in and api.github.com to read the player's username and contribution graph. Access is read-only and limited to public information. The app has no server of its own and uses no analytics, advertising, payment or AI services. The result picture is made on the iPhone and goes only where the player sends it.

5. REGIONS
The app works the same way in every region. It is in English. The daily board changes at midnight UTC for everyone.

6. REGULATED INDUSTRIES AND THIRD-PARTY MATERIAL
The app is not in a regulated industry. The only third-party content is the player's own GitHub username and contribution graph, read through GitHub's official API after the player approves it. The app contains no GitHub logos or artwork. All art, sound and music are generated by the app's own code.

7. IN-APP PURCHASE
None. The app is free and there is nothing to buy.
```
