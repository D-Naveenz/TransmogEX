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
const Location builtIn[]{
    {"TXEX", "H10", "Wardrobe", Kind::Wardrobe, {-1386.3042f, 1267.1194f, 123.1476f}},
    {"TXEX", "Northside", "Wardrobe", Kind::Wardrobe, {-1502.7657f, 2231.4819f, 22.4775f}, {0, 0, .300706f, .953717f}},
    {"TXEX", "Japantown", "Wardrobe", Kind::Wardrobe, {-787.8031f, 987.3224f, 29.2268f}, {0, 0, -.997194f, .074857f}},
    {"TXEX", "Glen", "Wardrobe", Kind::Wardrobe, {-1522.0165f, -972.4020f, 91.1912f}, {0, 0, 1, 0}},
    {"TXEX", "CorpoPlaza", "Wardrobe", Kind::Wardrobe, {-1619.3364f, 357.4474f, 50.0528f}, {0, 0, 1, 0}},
    {"TXEX", "H10", "Shower", Kind::Shower, {-1383.1106f, 1278.0741f, 123.1386f}, Facing(84.9329f), "#mq000_shower"},
    {"TXEX", "H10", "StoryShower", Kind::Shower, {-1383.28f, 1278.58f, 123.18f}},
    {"TXEX", "Northside", "Shower", Kind::Shower, {-1508.6138f, 2227.1814f, 22.2737f}, Facing(30.32418f), "#dlc6_apart_wat_nid_shower"},
    {"TXEX", "Glen", "Shower", Kind::Shower, {-1529.0867f, -969.4290f, 91.2159f}, Facing(-2.688f), "#dlc6_apart_hey_gle_shower"},
    {"TXEX", "Japantown", "Shower", Kind::Shower, {-778.5853f, 972.7643f, 29.0843f}, {0, 0, -.758055f, -.652191f}, "#dlc6_apart_wbr_jpn_shower"},
    {"TXEX", "CorpoPlaza", "Shower", Kind::Shower, {-1623.9797f, 352.9671f, 51.3442f}, {0, 0, .701374f, -.712794f}, "#dlc6_apart_cct_dtn_dvc_shower"},
    {"TXEX", "H10", "Toilet", Kind::Toilet, {-1379.219f, 1277.8975f, 123.1874f}, Facing(-95.09764f)},
    {"TXEX", "Northside", "Toilet", Kind::Toilet, {-1507.1392f, 2225.3669f, 22.205f}, Facing(-146.54706f)},
    {"TXEX", "Japantown", "Toilet", Kind::Toilet, {-781.7201f, 970.8059f, 28.2095f}, Facing(-172.1047f)},
    {"TXEX", "Glen", "Toilet", Kind::Toilet, {-1528.5679f, -974.2051f, 91.1763f}, Facing(179.867f)},
    {"TXEX", "CorpoPlaza", "Toilet", Kind::Toilet, {-1619.1439f, 352.3461f, 49.2127f}, Facing(180.31f)},
    {"TXEX", "H10", "TowelRack", Kind::TowelRack, {-1380.7721f, 1275.6711f, 124.3206f}, {0, 0, .675590f, .737278f}},
    {"TXEX", "Northside", "TowelRack", Kind::TowelRack, {-1508.1652f, 2225.1353f, 23.4444f}, {0, 0, -.461750f, .887010f}},
    {"TXEX", "Japantown", "TowelRack", Kind::TowelRack, {-780.5494f, 973.0651f, 29.7295f}, {0, 0, -.997194f, .074857f}},
    {"TXEX", "Glen", "TowelRack", Kind::TowelRack, {-1527.8914f, -971.0381f, 92.5320f}, Facing(90.0f)},
    {"TXEX", "CorpoPlaza", "TowelRack", Kind::TowelRack, {-1620.0029f, 352.1024f, 50.9169f}},
};

bool ValidKey(const std::string &text)
{
	return !text.empty() && text.size() <= 64 && std::ranges::all_of(text, [](char c)
	                                                                 { return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_'; });
}
} // namespace

std::vector<Location> Registry::List(const std::string &owner, const std::string &group) const
{
	const std::scoped_lock lock(mutex_);
	std::vector<Location> result;
	const auto matches = [&](const Location &entry)
	{
		return entry.owner == owner && (group.empty() || entry.group == group);
	};
	std::ranges::copy_if(builtIn, std::back_inserter(result), matches);
	std::ranges::copy_if(custom_, std::back_inserter(result), matches);
	return result;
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
