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
	const auto orbit = Advance(Axis::Orbit, 0.0f, 1.0f, 2.0f);
	const auto height = Advance(Axis::Height, 0.0f, 1.0f, 0.05f);
	const auto zoom = Advance(Axis::Zoom, 1.0f, -1.0f, 0.05f);
	const auto clampedHeight = Advance(Axis::Height, 0.54f, 1.0f, 0.05f);
	const auto clampedZoom = Advance(Axis::Zoom, 0.76f, -1.0f, 0.05f);
	const auto stopped = Advance(Axis::Orbit, orbit, -1.0f, 0.0f);
	const auto invalidZoom = Advance(Axis::Zoom, std::numeric_limits<float>::quiet_NaN(), 1.0f, 0.05f);
	const auto excessiveInput = Advance(Axis::Orbit, 0.0f, 50.0f, 0.05f);
	if (!Near(orbit, 0.10f) || !Near(height, 0.04f) || !Near(zoom, 0.96f) ||
	    !Near(clampedHeight, 0.55f) || !Near(clampedZoom, 0.75f) || !Near(stopped, orbit) ||
	    !Near(invalidZoom, 1.0f) || !Near(excessiveInput, 0.10f))
	{
		std::cerr << "Interaction Camera step or limits regressed.\n";
		return 1;
	}
}
