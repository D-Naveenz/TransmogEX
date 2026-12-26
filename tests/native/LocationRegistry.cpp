#include "Locations/LocationRegistry.hpp"

#include <iostream>
#include <limits>

int main()
{
	using namespace TransmogEX::Locations;
	Registry registry;
	const auto glen = registry.List("TXEX", "Glen");
	if (glen.empty() || registry.Find("TXEX", "Glen", glen.front().key) != glen.front() || registry.Find("TXEX", "Glen", "Missing") || !registry.List("TXEX", "Missing").empty())
	{
		std::cerr << "Built-in fixtures must be available independently of custom registration.\n";
		return 1;
	}

	const auto rack = registry.Find("TXEX", "H10", "TowelRack").value();
	const auto toilet = registry.Find("TXEX", "H10", "Toilet").value();
	const auto glenToilet = registry.Find("TXEX", "Glen", "Toilet").value();
	if (toilet.animation.position != std::array{-1379.708984f, 1277.796997f, 123.171997f} ||
	    glenToilet.animation.position != std::array{-1528.545044f, -974.101013f, 91.176270f} ||
	    toilet.animation.orientation[2] < 0.68f || glenToilet.animation.orientation[2] <= 0.0f)
	{
		std::cerr << "H10 and Glen must use the reference workspot origins facing out of their bowls.\n";
		return 1;
	}
	auto prompt = rack.prompt;
	prompt.position[2] += 0.25f;
	auto toiletPrompt = toilet.prompt;
	toiletPrompt.position[1] += 0.25f;
	auto seat = toilet.animation;
	seat.position[2] += 0.10f;
	if (rack.prompt.source != AnchorSource::Registry || rack.position == rack.prompt.position || toilet.prompt.source != AnchorSource::Registry || toilet.animation.source != AnchorSource::Registry || !registry.Calibrate("H10", "TowelRack", prompt, std::nullopt) || !registry.Calibrate("H10", "Toilet", toiletPrompt, seat))
		return 1;
	const auto adjusted = registry.Find("TXEX", "H10", "Toilet").value();
	if (adjusted.position != toilet.position || adjusted.prompt != toiletPrompt || adjusted.animation != seat || registry.Find("TXEX", "H10", "TowelRack")->prompt != prompt)
		return 1;
	for (const auto &fixture : registry.List("TXEX", "H10"))
	{
		if (fixture.key == "Toilet" && fixture != adjusted)
			return 1;
	}
	prompt.position[2] = std::numeric_limits<float>::quiet_NaN();
	if (registry.Calibrate("H10", "TowelRack", prompt, std::nullopt) || registry.Find("TXEX", "H10", "TowelRack") != rack || !registry.Calibrate("H10", "Toilet", std::nullopt, std::nullopt) || registry.Find("TXEX", "H10", "Toilet") != toilet || registry.Calibrate("H10", "Wardrobe", std::nullopt, seat))
		return 1;

	Location entry{"Example", "Loft", "Toilet", Kind::Toilet, {1, 2, 3}};
	if (registry.Register(entry, 10) != Registration::Added || registry.Register(entry, 10) != Registration::AlreadyRegistered || registry.Register(entry, 11) != Registration::Denied || registry.Find("Example", "Loft", "Toilet") != entry || registry.List("Example", "Loft") != std::vector{entry})
	{
		std::cerr << "Expected idempotent registration and namespace ownership.\n";
		return 1;
	}

	entry.position[0] = 4;
	if (registry.Register(entry, 10) != Registration::Conflict)
		return 1;
	entry.position[0] = std::numeric_limits<float>::infinity();
	if (registry.Register(entry, 10) != Registration::Invalid)
		return 1;
	entry.owner = "TXEX";
	if (registry.Register(entry, 10) != Registration::Denied || registry.List("TXEX", "Glen") != glen)
		return 1;

	std::cout << "Location registry tests passed.\n";
}
