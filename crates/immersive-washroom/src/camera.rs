//! Engine-independent stepping for the Washroom interaction camera.
//!
//! The game-side controller applies these offsets only while it owns the
//! active camera. It still performs room collision and perspective checks
//! before applying a new world transform.

use std::f32::consts::{PI, TAU};

/// Advances one camera axis using the numeric values in the redscript binding.
///
/// Axes 0 and 1 return a travel or lift delta. Axes 2 and 3 return the
/// accumulated yaw or pitch in radians. Travel consumes a normalized held
/// action and elapsed seconds. Drag axes consume relative mouse movement.
/// Invalid numeric input returns zero. An unknown axis leaves the value alone.
pub fn advance(axis: i32, current: f32, direction: f32, elapsed: f32) -> f32 {
    if !current.is_finite() || !direction.is_finite() || !elapsed.is_finite() {
        return 0.0;
    }

    let drag = direction.clamp(-48.0, 48.0);
    match axis {
        0 => direction.clamp(-1.0, 1.0) * elapsed.clamp(0.0, 0.05) * 1.65,
        1 => drag * 0.004,
        2 => wrapped_yaw(current + drag * 0.005),
        3 => (current + drag * 0.005).clamp(-1.4, 1.4),
        _ => current,
    }
}

fn wrapped_yaw(angle: f32) -> f32 {
    let remainder = angle % TAU;
    // Preserve the original remainder() tie rule at half a turn.
    let odd_turn = (angle % (2.0 * TAU)).abs() >= TAU;
    if remainder.abs() > PI || (remainder.abs() == PI && odd_turn) {
        remainder - TAU.copysign(remainder)
    } else {
        remainder
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn limits_axis_inputs_and_preserves_wrapping() {
        for (actual, expected) in [
            (advance(0, 0.0, 1.0, 2.0), 0.0825),
            (advance(0, 0.0, -1.0, 0.02), -0.033),
            (advance(1, 0.0, -10.0, 0.01), -0.04),
            (advance(1, 0.0, 500.0, 0.05), 0.192),
            (advance(2, 0.4, 20.0, 0.05), 0.5),
            (advance(2, PI, 20.0, 0.02), 0.1 - PI),
            (advance(2, PI, 0.0, 0.02), PI),
            (advance(3, 1.35, 48.0, 0.05), 1.4),
            (advance(3, 0.4, 0.0, 0.05), 0.4),
            (advance(9, 0.4, 12.0, 0.05), 0.4),
        ] {
            assert!((actual - expected).abs() < 0.0001, "{actual} != {expected}");
        }
        assert_eq!(advance(1, 0.0, f32::NAN, 0.02), 0.0);
    }
}
