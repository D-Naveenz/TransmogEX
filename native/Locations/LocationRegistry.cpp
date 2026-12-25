#include "LocationRegistry.hpp"

#include <algorithm>
#include <cmath>
#include <numbers>
#include <numeric>
#include <ranges>

namespace TransmogEX::Locations
{
namespace
{
std::array<float, 4> Facing(float degrees)
{
	const auto angle = degrees * std::numbers::pi_v<float> / 360.0f;
	return {0, 0, std::sin(angle), std::cos(angle)};
}

// Shower evidence and candidate fixture anchors are recorded in docs/compatibility.md.
const auto builtIn = []
{
	std::array fixtures{
	    Location{"TXEX", "H10", "Wardrobe", Kind::Wardrobe, {-1386.3042f, 1267.1194f, 123.1476f}},
	    Location{"TXEX", "Northside", "Wardrobe", Kind::Wardrobe, {-1502.7657f, 2231.4819f, 22.4775f}, {0, 0, .300706f, .953717f}},
	    Location{"TXEX", "Japantown", "Wardrobe", Kind::Wardrobe, {-787.8031f, 987.3224f, 29.2268f}, {0, 0, -.997194f, .074857f}},
	    Location{"TXEX", "Glen", "Wardrobe", Kind::Wardrobe, {-1522.0165f, -972.4020f, 91.1912f}, {0, 0, 1, 0}},
	    Location{"TXEX", "CorpoPlaza", "Wardrobe", Kind::Wardrobe, {-1619.3364f, 357.4474f, 50.0528f}, {0, 0, 1, 0}},
	    Location{"TXEX", "H10", "Shower", Kind::Shower, {-1383.1106f, 1278.0741f, 123.1386f}, Facing(84.9329f), "#mq000_shower"},
	    Location{"TXEX", "H10", "StoryShower", Kind::Shower, {-1383.28f, 1278.58f, 123.18f}},
	    Location{"TXEX", "Northside", "Shower", Kind::Shower, {-1508.6138f, 2227.1814f, 22.2737f}, Facing(30.32418f), "#dlc6_apart_wat_nid_shower"},
	    Location{"TXEX", "Glen", "Shower", Kind::Shower, {-1529.0867f, -969.4290f, 91.2159f}, Facing(-2.688f), "#dlc6_apart_hey_gle_shower"},
	    Location{"TXEX", "Japantown", "Shower", Kind::Shower, {-778.5853f, 972.7643f, 29.0843f}, {0, 0, -.758055f, -.652191f}, "#dlc6_apart_wbr_jpn_shower"},
	    Location{"TXEX", "CorpoPlaza", "Shower", Kind::Shower, {-1623.9797f, 352.9671f, 51.3442f}, {0, 0, .701374f, -.712794f}, "#dlc6_apart_cct_dtn_dvc_shower"},
	    Location{"TXEX", "H10", "Toilet", Kind::Toilet, {-1378.9633f, 1277.7616f, 123.1249f}, {0, 0, -.675590f, -.737278f}},
	    Location{"TXEX", "Northside", "Toilet", Kind::Toilet, {-1506.8584f, 2224.8855f, 22.2000f}, {0, 0, -.300706f, -.953717f}},
	    Location{"TXEX", "Japantown", "Toilet", Kind::Toilet, {-781.6398f, 970.2739f, 28.1689f}, {0, 0, -.074858f, -.997194f}},
	    Location{"TXEX", "Glen", "Toilet", Kind::Toilet, {-1528.5735f, -974.6248f, 91.1500f}, {0, 0, 0, -1}},
	    Location{"TXEX", "CorpoPlaza", "Toilet", Kind::Toilet, {-1619.1460f, 351.9691f, 49.2103f}, {0, 0, 0, 1}},
	    Location{"TXEX", "H10", "TowelRack", Kind::TowelRack, {-1380.7721f, 1275.6711f, 124.3206f}, {0, 0, .675590f, .737278f}},
	    Location{"TXEX", "Northside", "TowelRack", Kind::TowelRack, {-1508.1652f, 2225.1353f, 23.4444f}, {0, 0, -.461750f, .887010f}},
	    Location{"TXEX", "Japantown", "TowelRack", Kind::TowelRack, {-780.5494f, 973.0651f, 29.7295f}, {0, 0, -.997194f, .074857f}},
	    Location{"TXEX", "Glen", "TowelRack", Kind::TowelRack, {-1527.8914f, -971.0381f, 92.5320f}, Facing(90.0f)},
	    Location{"TXEX", "CorpoPlaza", "TowelRack", Kind::TowelRack, {-1620.0029f, 352.1024f, 50.9169f}},
	};
	// Walk-up points are independent of mesh origins and bench roots.
	const std::map<std::string, std::array<float, 3>> racks{
	    {"H10", {-1381.50f, 1275.73f, 124.05f}},
	    {"Northside", {-1508.02f, 2225.39f, 23.35f}},
	    {"Japantown", {-780.49f, 973.28f, 29.55f}},
	    {"Glen", {-1528.09f, -971.08f, 92.28f}},
	    {"CorpoPlaza", {-1620.21f, 352.16f, 50.65f}}};
	for (auto &fixture : fixtures)
	{
		fixture.prompt = {AnchorSource::Engine, fixture.position, fixture.orientation};
		fixture.animation = fixture.prompt;
		if (fixture.kind == Kind::TowelRack)
		{
			fixture.prompt = {AnchorSource::Registry, racks.at(fixture.group), fixture.orientation};
			fixture.animation = {AnchorSource::Registry, fixture.position, fixture.orientation};
		}
		if (fixture.kind == Kind::Toilet)
		{
			auto approach = fixture.position;
			const auto z = fixture.orientation[2];
			const auto w = fixture.orientation[3];
			approach[0] -= 0.55f * (2 * z * w);
			approach[1] += 0.55f * (1 - 2 * z * z);
			approach[2] += 0.75f;
			fixture.prompt = {AnchorSource::Registry, approach, fixture.orientation};
			fixture.animation = {AnchorSource::Registry, fixture.position, {0, 0, w, -z}};
			if (fixture.group == "H10")
			{
				fixture.prompt.position = {-1380.42f, 1277.81f, 123.87f};
				fixture.animation = {AnchorSource::Registry, {-1379.708984f, 1277.796997f, 123.171997f}, Facing(86.943001f)};
			}
			if (fixture.group == "Glen")
			{
				fixture.animation = {AnchorSource::Registry, {-1528.545044f, -974.101013f, 91.176270f}, Facing(2.193000f)};
			}
		}
	}
	return fixtures;
}();

bool ValidAnchor(const Anchor &anchor, const Location &fixture)
{
	float distanceSquared = 0.0f;
	for (std::size_t axis = 0; axis < anchor.position.size(); ++axis)
	{
		const auto offset = anchor.position[axis] - fixture.position[axis];
		distanceSquared += offset * offset;
	}
	const auto &rotation = anchor.orientation;
	const auto norm = std::inner_product(rotation.begin(), rotation.end(), rotation.begin(), 0.0f);
	return distanceSquared <= 9.0f && std::abs(norm - 1.0f) <= 0.01f;
}

bool ValidKey(const std::string &text)
{
	return !text.empty() && text.size() <= 64 && std::ranges::all_of(text, [](char c)
	                                                                 { return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_'; });
}
} // namespace

std::optional<Location> Registry::Find(const std::string &owner, const std::string &group, const std::string &key) const
{
	const auto matches = [&](const Location &entry)
	{
		return entry.owner == owner && entry.group == group && entry.key == key;
	};
	const std::scoped_lock lock(mutex_);
	if (owner == "TXEX")
	{
		const auto override = calibrated_.find({group, key});
		if (override != calibrated_.end())
			return override->second;
		const auto found = std::ranges::find_if(builtIn, matches);
		return found != std::end(builtIn) ? std::optional{*found} : std::nullopt;
	}
	const auto found = std::ranges::find_if(custom_, matches);
	return found != custom_.end() ? std::optional{*found} : std::nullopt;
}

std::vector<Location> Registry::List(const std::string &owner, const std::string &group) const
{
	const std::scoped_lock lock(mutex_);
	std::vector<Location> result;
	const auto matches = [&](const Location &entry)
	{
		return entry.owner == owner && (group.empty() || entry.group == group);
	};
	for (const auto &fixture : builtIn | std::views::filter(matches))
	{
		const auto override = calibrated_.find({fixture.group, fixture.key});
		result.push_back(override != calibrated_.end() ? override->second : fixture);
	}
	std::ranges::copy_if(custom_, std::back_inserter(result), matches);
	return result;
}

bool Registry::Calibrate(const std::string &group, const std::string &key,
                         std::optional<Anchor> prompt, std::optional<Anchor> animation)
{
	const auto found = std::ranges::find_if(builtIn, [&](const Location &fixture)
	                                        { return fixture.group == group && fixture.key == key; });
	if (found == builtIn.end() || (found->kind != Kind::Toilet && found->kind != Kind::TowelRack))
		return false;

	auto fixture = *found;
	bool valid = true;
	if (prompt && fixture.prompt.source == AnchorSource::Registry)
	{
		if (ValidAnchor(*prompt, fixture))
			fixture.prompt = {AnchorSource::Registry, prompt->position, prompt->orientation};
		else
			valid = false;
	}
	if (animation)
	{
		if (ValidAnchor(*animation, fixture))
			fixture.animation = {AnchorSource::Registry, animation->position, animation->orientation};
		else
			valid = false;
	}
	const std::scoped_lock lock(mutex_);
	if (fixture == *found)
		calibrated_.erase({group, key});
	else
		calibrated_.insert_or_assign({group, key}, std::move(fixture));
	return valid;
}

Registration Registry::Register(Location location, std::uint64_t credential)
{
	if (location.owner == "TXEX")
		return Registration::Denied;
	const auto finite = [](float value)
	{ return std::isfinite(value); };
	const auto &rotation = location.orientation;
	const auto length = std::inner_product(rotation.begin(), rotation.end(), rotation.begin(), 0.0f);
	if (!credential || !ValidKey(location.owner) || !ValidKey(location.group) || !ValidKey(location.key) || location.kind < Kind::Wardrobe || location.kind > Kind::TowelRack || !std::ranges::all_of(location.position, finite) || !std::isfinite(length) || std::abs(length - 1.0f) > 0.01f)
		return Registration::Invalid;

	const std::scoped_lock lock(mutex_);
	const auto owner = credentials_.find(location.owner);
	if (owner != credentials_.end() && owner->second != credential)
		return Registration::Denied;
	const auto previous = std::ranges::find_if(custom_, [&](const Location &entry)
	                                           { return entry.owner == location.owner && entry.group == location.group && entry.key == location.key; });
	if (previous != custom_.end())
		return *previous == location ? Registration::AlreadyRegistered : Registration::Conflict;
	auto [claim, inserted] = credentials_.try_emplace(location.owner, credential);
	try
	{
		custom_.push_back(std::move(location));
	}
	catch (...)
	{
		if (inserted)
			credentials_.erase(claim);
		throw;
	}
	return Registration::Added;
}
} // namespace TransmogEX::Locations
