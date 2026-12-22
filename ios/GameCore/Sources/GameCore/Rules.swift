/// Every number that shapes how the game plays. The field is 720 x 1200 on every device,
/// so scores stay comparable.
public enum Rules {
    /// Raise this whenever a change would make an old replay play out differently.
    public static let version = 1

    public static let step = 1.0 / 240
    public static let width = 720.0
    public static let height = 1200.0
    public static let left = 12.0
    public static let right = 708.0
    public static let top = 12.0

    // Wall
    public static let rows = 7
    public static let maxColumns = 14
    public static let pitch = 48.0
    public static let cell = 41.0
    /// Leaves a lane above the wall for the ball to break through into.
    public static let wallTop = 190.0
    /// Hits a brick takes, by level. Most break at once, so the opening never drags.
    static let hits = [0, 1, 1, 2, 3]
    static let goldHits = 4

    // Paddle and ball
    public static let paddleY = 1118.0
    public static let paddleHeight = 20.0
    public static let paddleWidth = 116.0
    public static let widePaddleWidth = 184.0
    public static let ballRadius = 10.0
    /// Paddle movement closes this share of the gap each step: about 6 ms behind the thumb.
    static let paddleFollow = 0.5
    static let baseSpeed = 760.0
    static let speedGainPerBrick = 0.005
    static let maxSpeedGain = 0.3
    static let maxBounceAngle = 62.0 * DetMath.pi / 180
    /// sin(18 degrees): keeps the ball from skating sideways forever.
    static let minVerticalShare = 0.3090169943749474

    // Lives and balls
    public static let startingLives = 3
    public static let maxLives = 7
    public static let maxBalls = 12
    static let respawnTime = 0.9
    static let clearingTime = 1.1

    // Power-ups
    public static let fireTime = 7.0
    public static let wideTime = 15.0
    public static let capsuleHalfWidth = 26.0
    public static let capsuleHalfHeight = 13.0
    static let maxFalling = 3
    static let dropChance = [0, 0.06, 0.09, 0.13, 0.17]
    static let pityDrop = 22

    // Combo and score. Points follow the brick's level, never the raw contribution count.
    static let comboWindow = 2.0
    static let bricksPerMultiplier = 6
    static let maxMultiplier = 5
    static let hitPoints = 5
    static let pointsPerLevel = 25
    static let goldPoints = 500

    // Pull: rest days charge it
    public static let maxPulls = 3.0
    static let startingPulls = 1.0
    static let pullPerRestTile = 0.25
    static let pullPerSecond = 0.04
    public static let pullTime = 0.55
    static let pullTurnRate = 7.5
    static let pullSpeedUp = 1.2

    // Squash merge: the last bricks slide together, and one hit merges them all
    static let squashShare = 0.15
    static let squashMinimum = 3
    public static let squashSlideTime = 0.6
    static let squashHomingStart = 0.5
    static let squashHomingGain = 0.4
    static let squashHomingMax = 3.0
    static let mergeInterval = 0.075
    static let approachTime = 0.2
}
