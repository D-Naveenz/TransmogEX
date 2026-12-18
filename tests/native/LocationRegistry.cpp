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
	const auto bowlOffset = toilet.position[0] - toilet.animation.position[0];
	if (bowlOffset < 0.40f || bowlOffset > 0.50f || toilet.animation.orientation != toilet.orientation || toilet.animation.position[2] != toilet.position[2])
	{
		std::cerr << "H10's workspot must face outward from the bowl at floor height.\n";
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
