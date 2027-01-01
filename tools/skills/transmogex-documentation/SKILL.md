---
name: transmogex-documentation
description: Document TransmogEX and Immersive Washroom changes that affect mod APIs, saves, engine bindings, lifecycle, or the build and release workflow. Use when writing or reviewing source documentation and recording game-specific evidence.
---

# Document TransmogEX code and interfaces

Start with the caller and the contract it relies on. Make public APIs usable by a mod author who has only the shipped API documentation. Put the details needed to maintain engine boundaries beside the code that crosses them. Keep ordinary internal helpers concise.

- Document what a public function does, who should call it, when it is safe, and what its results and failures mean. Describe parameters in terms of the game's data. Include an example if it teaches a non-obvious sequence, such as acquiring and completing a clothing interaction handle.
- For save-owned types, identifiers, and formats, document the qualified name or data contract, compatibility with previous versions, and how readers handle unavailable or invalid data. Keep write gates and backup invariants next to the code that enforces them.
- When clothing records come from optional mods, distinguish a saved item ID from its current record and preview availability. Document whether applying a partial outfit changes its selection or its saved parts.
- For callbacks and state changes, name the source and lifecycle phase, the thread when it matters, and the cleanup or retry behavior. Explain which session or actor owns each handle and how stale, duplicate, or out-of-order events are handled.
- For unsafe Rust and native bindings, use `# Safety` for caller obligations. Document why a call or layout is valid, engine allocation and ownership, callback or handle lifetimes, and the required RED4ext and game versions. Explain the effect of a failed registration or ABI mismatch.
- Tie observed game behavior to a verified build, dependency version or commit, and the matching dated evidence in `docs/evidence/`. State what was observed and what remains an assumption. For example, a save-stream read can succeed before the world restore fails. The native reader and the session-ready caller depend on different evidence. See [the 2.51 save-stream investigation](../../../docs/evidence/2.51-save-stream.md).
- Record header inspection, compilation, and in-game observations separately. An SDK callback declaration can justify a source compatibility adapter. Verify its delivery and timing in the game before documenting a lifecycle guarantee.
- When comparing lifecycle callbacks, record their order and timing on each tested route. Document callbacks from startup or pregame separately from those emitted by a playable session.
- For a native hook selected from a virtual table, record the implementing class, slot, and checked executable entry. Two receivers of the same virtual phase can run at different points in the dispatcher. Keep that distinction visible when assessing cleanup timing.
- When a timer hands work back to a game system, document the queue boundary and how stale requests are rejected. Use thread IDs from live logs to check dispatch assumptions.
- When an engine handoff relies on a transform, identify its coordinate space. Log the intended world anchor and the reported transform so a coordinate mismatch can be distinguished from a lost camera or workspot.
- When separating an optional mod from its framework, compile the framework with a small independent consumer and without the optional mod's scripts. Record that result separately from compilation and runtime tests of the combined package.
- For an engine address failure, record the resolver hash, the corresponding SDK symbol, the executable version, and the code path that invokes it. Check the matching address map before treating the SDK declaration as evidence of runtime support.
- For an SDK upgrade, record the fork commit and the nested SDK commit separately. Check removed or repurposed relocations used by the bindings against the target game's address map. Report that check separately from live execution of those code paths.
- When replacing a save codec, add an independently produced byte-level fixture from the previous writer and test older reader versions before removing the old implementation.

Update contributor instructions, public interface docs, and compatibility notes when their contracts change. Follow the [documentation index](../../../docs/README.md) and the repository changelog rules. Record the full investigation in one place. Source comments should explain the decision the evidence supports and point to that investigation.

At the end of a substantive change, review whether a demonstrated mistake or successful approach exposes a reusable documentation lesson. Make a narrow update to this skill when it will improve future work. Keep build-specific observations in the evidence record and avoid turning a one-off finding into a standing rule.
