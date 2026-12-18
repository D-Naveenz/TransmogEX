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

struct Location
{
	std::string owner, group, key;
	Kind kind{};
	std::array<float, 3> position{};
	std::array<float, 4> orientation{0, 0, 0, 1};
	std::string node;

	bool operator==(const Location &) const = default;
};

class Registry
{
  public:
	std::optional<Location> Find(const std::string &owner, const std::string &group, const std::string &key) const;
	std::vector<Location> List(const std::string &owner, const std::string &group) const;
	Registration Register(Location location, std::uint64_t credential);

  private:
	mutable std::mutex mutex_;
	std::map<std::string, std::uint64_t> credentials_;
	std::vector<Location> custom_;
};

void RegisterLocationNative();
} // namespace TransmogEX::Locations
