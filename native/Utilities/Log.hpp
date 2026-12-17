#pragma once

#include <RED4ext/Api/v1/Logger.hpp>

namespace TransmogEX::Utilities
{
enum class LogLevel
{
    Info,
    Warning,
    Error
};

class Log
{
public:
    static void Initialize(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Logger& logger)
    {
        handle_ = handle;
        logger_ = &logger;
    }

    template<typename... Args>
    static void Write(LogLevel level, const char* format, Args... args)
    {
        switch (level)
        {
        case LogLevel::Info:
            logger_->InfoF(handle_, format, args...);
            break;
        case LogLevel::Warning:
            logger_->WarnF(handle_, format, args...);
            break;
        case LogLevel::Error:
            logger_->ErrorF(handle_, format, args...);
            break;
        }
    }

    template<typename... Args>
    static void Info(const wchar_t* format, Args... args)
    {
        logger_->InfoWF(handle_, format, args...);
    }

private:
    static inline RED4ext::v1::PluginHandle handle_{};
    static inline const RED4ext::v1::Logger* logger_{};
};
}
