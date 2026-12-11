# 🎮 GitBreakout

A GitHub-themed breakout game where your contribution graph becomes the game board. Play through dynamic levels based on your GitHub activity, complete with power-ups, visual effects, and a professional demo recording system.

## 🎯 Features

- **Dynamic Levels**: 12 levels generated from your GitHub contribution data
  - 4 quarterly levels (Q1-Q4 2026)
  - 1 boss level (Best of Year)
  - Plus 7 additional challenge levels
  
- **Power-ups**:
  - 🎾 **Multi-Ball**: Split your ball into 3 projectiles
  - 📏 **Wide Paddle**: Increase paddle width for easier catches
  - 🔥 **Fireball**: Penetrating ball that breaks through multiple bricks
  - ❤️ **Extra Life**: Gain an additional life
  
- **Visual Polish**:
  - Smooth animations and particle effects
  - GitHub-style contribution graph visualization
  - Real-time score tracking and combo system
  - Responsive design for all screen sizes
  
- **Demo Recording**:
  - Full HD (1920×1080) video recording
  - AI paddle automation for hands-free playthrough
  - Intelligent fast-forwarding with visual badges
  - H.264 MP4 encoding with ffmpeg

## 🚀 Quick Start

### Play Online
```bash
# Start local server
python3 -m http.server 8791

# Open in browser
open http://localhost:8791/GitBreakout.html
```

### Record a Demo Video
```bash
# Install dependencies (one time)
mkdir -p /tmp/gbrec && cd /tmp/gbrec && npm install playwright

# Record full playthrough with your GitHub username
NODE_PATH=/tmp/gbrec/node_modules node tools/record-demo.cjs [username] [url] [output.mp4]

# Example:
NODE_PATH=/tmp/gbrec/node_modules node tools/record-demo.cjs madhukoseke http://localhost:8791/GitBreakout.html demo/my-demo.mp4
```

## 🎮 How to Play

1. **Enter Username**: Enter your GitHub username on the title screen
2. **Select Level**: Choose a level to play
3. **Control Paddle**: Use arrow keys or mouse to move your paddle
4. **Break Bricks**: Hit bricks to clear the level and earn points
5. **Collect Power-ups**: Catch falling power-ups for special abilities
6. **Complete Campaign**: Clear all levels to finish the game

### Keyboard Controls
- **← →** / **A D**: Move paddle left/right
- **Mouse**: Move paddle to cursor position
- **P**: Pause/Resume
- **Spacebar**: Launch ball from paddle

## 🛠️ Project Structure

```
gitbreakout/
├── js/
│   ├── 00-core.js          # Core game engine
│   ├── 10-audio.js         # Sound effects & music
│   ├── 20-data.js          # GitHub API integration
│   ├── 30-fx.js            # Particle effects & animations
│   ├── 40-game.js          # Game logic & physics
│   ├── 50-background.js    # Background rendering
│   └── 60-ui.js            # UI components & overlays
├── styles.css              # Styling
├── index.template.html     # HTML template
├── build.py                # Build script (bundles JS + HTML)
├── tests/
│   └── smoke.js            # Smoke tests
├── tools/
│   └── record-demo.cjs     # Demo recording tool
└── fonts/                  # Custom fonts (Contrib)
```

## 🏗️ Build & Test

### Build Game Bundle
```bash
python3 build.py
# Outputs: GitBreakout.html (~150 KB, minified)
```

### Run Tests
```bash
npm install  # (one time)
node tests/smoke.js
```

### Full Build & Test
```bash
python3 build.py && node tests/smoke.js
```

## 📊 Game Mechanics

### Scoring System
- **Basic brick**: 100 points
- **Combo multiplier**: +10% per consecutive hits (max 3×)
- **Power-up catch**: 200 bonus points
- **Level clear**: Star bonus based on performance

### Physics
- Ball bounces off paddle, walls, and bricks
- Paddle width increases with power-up
- Multi-ball splitting creates unpredictable trajectories
- Fireball penetrates through multiple bricks

### Difficulty Scaling
- Speed increases per level
- Brick density increases with progression
- Power-up spawn rates vary by difficulty

## 🎥 Demo Video

A pre-recorded demo showing the full campaign playthrough:
```
demo/gitbreakout-demo-madhukoseke.mp4 (14 MB, 2:26 duration)
- 5 levels completed with AI paddle
- 10× fast-forwarding during calm stretches
- Final score: 89,185
```

## 🔗 Integration

### GitHub API
- Fetches user contribution data for the past year
- Generates dynamic level layouts based on commit frequency
- Shows contribution graph with interactive tooltips
- Respects GitHub API rate limits

### Data Model
- Quarterly contribution summaries
- Brick density based on commit counts
- Level progression tied to calendar quarters

## 📱 Browser Support

- Chrome/Chromium 90+
- Firefox 88+
- Safari 14+
- Edge 90+

## 🎨 Customization

Edit `styles.css` for colors and animations. The game uses CSS variables for theming:
```css
--primary: #0969da;    /* GitHub Blue */
--success: #1a7f37;    /* Contribution Green */
--danger: #d1242f;     /* Error Red */
--warning: #9e6a03;    /* Warning Yellow */
```

## 🧪 Testing

The smoke test suite validates:
- ✅ Game initialization and UI rendering
- ✅ Physics and collision detection
- ✅ Power-up mechanics
- ✅ Score tracking and progression
- ✅ AI paddle behavior
- ✅ Error handling and edge cases

```bash
node tests/smoke.js
# Output: 50+ test cases covering all major features
```

## 🚀 Performance

- **Bundle Size**: ~150 KB (minified HTML + inline JS + CSS)
- **Initial Load**: <1s on 4G
- **60 FPS**: Smooth animations on most devices
- **Memory**: <50 MB footprint

## 🤖 AI Paddle

The optional AI mode:
- Automatically tracks ball position
- Predicts landing zone
- Optimal paddle positioning
- Usable in demo recording for hands-free playthroughs

```js
// Enable AI
window.GitBreakout.ai(true);

// Disable AI
window.GitBreakout.ai(false);
```

## 📡 API Reference

```js
// Game state
window.GitBreakout.state  // Returns current game state

// Controls
window.GitBreakout.ai(enabled)        // Toggle AI paddle
window.GitBreakout.speed(multiplier)  // Set game speed (1 = normal)
window.GitBreakout.spawnPowerup(type) // Spawn power-up: 'wide', 'multi', 'fire', 'life'

// Debug
window.GitBreakout.forceClear()       // Clear all bricks (debug)
```

## 🎓 Built For

Hackathon project showcasing:
- Vanilla JavaScript game development
- Real-time physics simulation
- API integration
- Performance optimization
- Video encoding and automation

## 📝 License

MIT License - feel free to use, modify, and distribute!

## 🤝 Contributing

Found a bug? Want to add a feature? Submit an issue or PR!

---

**Play now:** https://github.com/madhukoseke/gitbreakout

Happy gaming! 🎮
