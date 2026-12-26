#include "Wardrobe/SaveSourceState.hpp"

#include <iostream>

using TransmogEX::Wardrobe::ParseSaveSlot;
using TransmogEX::Wardrobe::SaveSourceState;
using namespace std::string_view_literals;

int main()
{
	if (ParseSaveSlot("ManualSave-12") != "ManualSave-12" ||
	    ParseSaveSlot("QuickSave-0/sav.dat") != "QuickSave-0" ||
	    ParseSaveSlot("AutoSave-7\\sav.dat") != "AutoSave-7" ||
	    ParseSaveSlot("PointOfNoReturnSave-2") != "PointOfNoReturnSave-2")
	{
		std::cerr << "Expected save-slot forms were rejected.\n";
		return 1;
	}
	for (const auto invalid : {""sv, "AutoSave-"sv, "-1"sv, "QuickSave-1\\"sv, "AutoSave-1/metadata.9.json"sv,
	                           "../QuickSave-0/sav.dat"sv, "C:\\Saves\\ManualSave-1"sv, "QuickSave-1\0/sav.dat"sv})
	{
		if (ParseSaveSlot(invalid))
		{
			std::cerr << "An invalid save-slot form was accepted.\n";
			return 1;
		}
	}

	SaveSourceState state;
	const auto explicitLoad = state.Begin();
	const auto quickload = state.Begin();
	if (state.Complete(explicitLoad, true, "manual") || !state.Complete(quickload, true, "quick"))
	{
		std::cerr << "An older callback could overwrite a newer attempt.\n";
		return 1;
	}
	const auto restored = state.Ready(true);
	if (restored.attempt != quickload || restored.fingerprint != "quick" || state.Ready(true).fingerprint)
	{
		std::cerr << "A restored session did not consume its fingerprint exactly once.\n";
		return 1;
	}

	const auto previous = state.Begin();
	state.Complete(previous, true, "previous");
	const auto failed = state.Begin();
	state.Complete(failed, false, "failed");
	const auto afterFailure = state.Ready(true);
	if (afterFailure.attempt != failed || afterFailure.fingerprint)
	{
		std::cerr << "A failed load supplied a fingerprint.\n";
		return 1;
	}

	// The native callback completed, then world restore failed before a session callback.
	const auto abandoned = state.Begin();
	state.Complete(abandoned, true, "abandoned");
	const auto retry = state.Begin();
	const auto retryCompleted = state.Complete(retry, true, "retry");
	const auto retryReady = state.Ready(true);
	if (!retryCompleted || retryReady.attempt != retry || retryReady.fingerprint != "retry")
	{
		std::cerr << "A retry after a failed world restore did not supply its own fingerprint.\n";
		return 1;
	}

	const auto ending = state.Begin();
	if (state.End().attempt != ending || state.Complete(ending, true, "ended") || state.Ready(true).fingerprint)
	{
		std::cerr << "A callback completed after the session ended and became usable.\n";
		return 1;
	}
	const auto pending = state.Begin();
	state.Complete(pending, true, "pending");
	const auto newGame = state.Ready(false);
	if (newGame.attempt != pending || newGame.fingerprint || state.Ready(true).fingerprint)
	{
		std::cerr << "A new game kept a pending fingerprint.\n";
		return 1;
	}

	const auto abandonedAgain = state.Begin();
	state.Complete(abandonedAgain, true, "abandoned");
	const auto late = state.Begin();
	const auto earlyReady = state.Ready(true);
	if (earlyReady.attempt != late || earlyReady.fingerprint || state.Complete(late, true, "late") ||
	    state.Ready(true).fingerprint)
	{
		std::cerr << "Session/Ready accepted an abandoned or late fingerprint during a retry.\n";
		return 1;
	}
}
