#pragma once

#include <array>
#include <cstdint>
#include <map>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

namespace TransmogEX::Locations
{
enum class Kind : std::int32_t
{
	Wardrobe = 1,
	Shower,
	Toilet,
	TowelRack
};
enum class Registration : std::int32_t
{
	Invalid = 0,
	Added,
	AlreadyRegistered,
	Conflict,
	Denied
};

enum class AnchorSource : std::int32_t
{
	Unspecified,
	Engine,
	Registry
};

struct Anchor
{
	AnchorSource source{};
	std::array<float, 3> position{};
	std::array<float, 4> orientation{0, 0, 0, 1};

	bool operator==(const Anchor &) const = default;
};

struct Location
{
	std::string owner, group, key;
	Kind kind{};
	std::array<float, 3> position{};
	std::array<float, 4> orientation{0, 0, 0, 1};
	std::string node;
	Anchor prompt, animation;

	bool operator==(const Location &) const = default;
};

class Registry
{
  public:
	std::optional<Location> Find(const std::string &owner, const std::string &group, const std::string &key) const;
	std::vector<Location> List(const std::string &owner, const std::string &group) const;
	// A missing anchor restores that anchor's shipped default.
	bool Calibrate(const std::string &group, const std::string &key,
	               std::optional<Anchor> prompt, std::optional<Anchor> animation);
	Registration Register(Location location, std::uint64_t credential);

  private:
	mutable std::mutex mutex_;
	std::map<std::string, std::uint64_t> credentials_;
	std::vector<Location> custom_;
	std::map<std::pair<std::string, std::string>, Location> calibrated_;
};

void RegisterLocationNative();
} // namespace TransmogEX::Locations
