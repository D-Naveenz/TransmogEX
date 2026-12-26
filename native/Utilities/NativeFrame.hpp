#pragma once

#include <cstdint>

namespace RED4ext::rtti
{
struct IType;
}

namespace TransmogEX::Utilities
{
// The two pinned SDKs give the last, unused native handler argument different
// source types. Match each SDK's registration template without a function cast.
#if defined(TRANSMOGEX_RUST_FRAMEWORK) || defined(TRANSMOGEX_RUST_WASHROOM)
using NativeCallContext = std::int64_t;
#else
using NativeCallContext = const RED4ext::rtti::IType*;
#endif
}
