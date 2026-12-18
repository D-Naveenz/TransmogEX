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
