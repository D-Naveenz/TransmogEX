#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <numbers>

namespace TransmogEX::Camera
{
enum class Axis
{
	Travel,
	Lift,
	Yaw,
	Pitch
};

inline float Advance(Axis axis, float current, float direction, float elapsed)
{
	if (!std::isfinite(current) || !std::isfinite(direction) || !std::isfinite(elapsed))
		return 0.0f;
	const auto mouse = std::clamp(direction, -48.0f, 48.0f);
	switch (axis)
	{
	case Axis::Travel:
		return std::clamp(direction, -1.0f, 1.0f) * std::clamp(elapsed, 0.0f, 0.05f) * 1.65f;
	case Axis::Lift:
		return mouse * 0.004f;
	case Axis::Yaw:
		return std::remainder(current + mouse * 0.005f, 2.0f * std::numbers::pi_v<float>);
	case Axis::Pitch:
		return std::clamp(current + mouse * 0.005f, -1.40f, 1.40f);
	}
	return current;
}

void RegisterInteractionCamera();
#if defined(TRANSMOGEX_RUST_WASHROOM)
using CameraStep = float (*)(std::int32_t, float, float, float);
void SetCameraStep(CameraStep step);
#endif
} // namespace TransmogEX::Camera
