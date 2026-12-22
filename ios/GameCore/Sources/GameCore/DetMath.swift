/// sin, cos and atan2 built only from + - * / and square root.
///
/// IEEE 754 rounds those the same way on every platform. System math libraries may
/// differ in the last bit, which is enough to make a replay drift off course.
enum DetMath {
    static let pi = 3.141592653589793

    static func sin(_ angle: Double) -> Double {
        let turn = 2 * pi
        var x = angle - turn * (angle / turn).rounded()
        if x > pi / 2 { x = pi - x } else if x < -pi / 2 { x = -pi - x }
        // Taylor series, accurate to about 1e-13 on [-pi/2, pi/2]
        let x2 = x * x
        var term = x
        var sum = x
        var n = 1.0
        while n < 17 {
            term = -term * x2 / ((n + 1) * (n + 2))
            sum += term
            n += 2
        }
        return sum
    }

    static func cos(_ angle: Double) -> Double {
        sin(angle + pi / 2)
    }

    static func atan2(_ y: Double, _ x: Double) -> Double {
        if x == 0 && y == 0 { return 0 }
        // The half-angle form stays accurate everywhere except the negative x axis.
        let r = length(x, y)
        if x < 0 && abs(y) < 1e-12 * r { return y < 0 ? -pi : pi }
        return 2 * atan(y / (r + x))
    }

    static func length(_ x: Double, _ y: Double) -> Double {
        (x * x + y * y).squareRoot()
    }

    private static func atan(_ value: Double) -> Double {
        if value < 0 { return -atan(-value) }
        if value > 1 { return pi / 2 - atan(1 / value) }
        // Halve the angle twice so the series converges quickly.
        var x = value / (1 + (1 + value * value).squareRoot())
        x = x / (1 + (1 + x * x).squareRoot())
        let x2 = x * x
        var power = x
        var sum = x
        var n = 3.0
        var sign = -1.0
        while n < 19 {
            power *= x2
            sum += sign * power / n
            sign = -sign
            n += 2
        }
        return 4 * sum
    }
}
