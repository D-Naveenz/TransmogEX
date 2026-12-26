#include "Camera/InteractionCamera.hpp"

#include <cmath>
#include <iostream>
#include <limits>

using TransmogEX::Camera::Advance;
using TransmogEX::Camera::Axis;

namespace
{
bool Near(float actual, float expected)
{
	return std::abs(actual - expected) < 0.0001f;
}
}

int main()
{
	const auto travel = Advance(Axis::Travel, 0.0f, 1.0f, 2.0f);
	const auto reverse = Advance(Axis::Travel, 0.0f, -1.0f, 0.02f);
	const auto lift = Advance(Axis::Lift, 0.0f, -10.0f, 0.01f);
	const auto yaw = Advance(Axis::Yaw, 0.4f, 20.0f, 0.05f);
	const auto pitch = Advance(Axis::Pitch, 1.35f, 48.0f, 0.05f);
	const auto wrapped = Advance(Axis::Yaw, std::numbers::pi_v<float>, 20.0f, 0.02f);
	const auto noMouse = Advance(Axis::Pitch, 0.4f, 0.0f, 0.05f);
	const auto invalid = Advance(Axis::Lift, 0.0f, std::numeric_limits<float>::quiet_NaN(), 0.02f);
	if (!Near(travel, 0.0825f) || !Near(reverse, -0.033f) || !Near(lift, -0.04f) ||
	    !Near(yaw, 0.5f) || !Near(pitch, 1.4f) || !Near(wrapped, 0.1f - std::numbers::pi_v<float>) ||
	    !Near(noMouse, 0.4f) || !Near(invalid, 0.0f) || !Near(Advance(Axis::Lift, 0.0f, 500.0f, 0.05f), 0.192f))
	{
		std::cerr << "Interaction Camera step or limits regressed.\n";
		return 1;
	}
}
