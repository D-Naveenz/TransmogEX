#pragma once

#include <algorithm>
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <utility>

namespace TransmogEX::Wardrobe
{
inline std::optional<std::string_view> ParseSaveSlot(std::string_view name)
{
	constexpr std::string_view suffix = "/sav.dat";
	if (name.ends_with(suffix) || name.ends_with("\\sav.dat"))
		name.remove_suffix(suffix.size());
	const auto dash = name.find_last_of('-');
	if (name.size() > 80 || dash == name.npos || dash == 0 || dash + 1 == name.size() ||
	    !std::ranges::all_of(name.substr(0, dash), [](char c)
	                         { return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z'); }) ||
	    !std::ranges::all_of(name.substr(dash + 1), [](char c)
	                         { return c >= '0' && c <= '9'; }))
		return std::nullopt;
	return name;
}

struct SaveSourceObservation
{
	std::uint64_t attempt{};
	std::optional<std::string> fingerprint;
};

// The hook and session callbacks serialize access with sourceMutex.
class SaveSourceState
{
  public:
	std::uint64_t Begin()
	{
		pending_ = {++sequence_, std::nullopt};
		return pending_.attempt;
	}

	bool Complete(std::uint64_t attempt, bool success, std::optional<std::string> fingerprint)
	{
		if (!attempt || attempt != pending_.attempt)
			return false;
		pending_.fingerprint = success ? std::move(fingerprint) : std::nullopt;
		return true;
	}

	SaveSourceObservation End()
	{
		return std::exchange(pending_, {});
	}

	SaveSourceObservation Ready(bool restored)
	{
		auto observation = End();
		if (!restored)
			observation.fingerprint.reset();
		return observation;
	}

  private:
	std::uint64_t sequence_{};
	SaveSourceObservation pending_;
};
} // namespace TransmogEX::Wardrobe
