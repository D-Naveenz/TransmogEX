#pragma once

#include <algorithm>
#include <cmath>
#include <numbers>

namespace TransmogEX::Camera
{
enum class Axis
{
	Orbit,
	Height,
	Zoom
};

inline float Advance(Axis axis, float current, float direction, float elapsed)
{
	if (!std::isfinite(current) || !std::isfinite(direction) || !std::isfinite(elapsed))
		return axis == Axis::Zoom ? 1.0f : 0.0f;
	const auto step = std::clamp(direction, -1.0f, 1.0f) * std::clamp(elapsed, 0.0f, 0.05f);
	switch (axis)
	{
	case Axis::Orbit:
		return std::remainder(current + step * 2.0f, 2.0f * std::numbers::pi_v<float>);
	case Axis::Height:
		return std::clamp(current + step * 0.8f, -0.30f, 0.55f);
	case Axis::Zoom:
		return std::clamp(current + step * 0.8f, 0.75f, 1.80f);
	}
	return current;
}

void RegisterInteractionCamera();
} // namespace TransmogEX::Camera
