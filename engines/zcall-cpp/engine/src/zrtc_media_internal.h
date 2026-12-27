// SPDX-License-Identifier: BSD-3-Clause
#pragma once

#include "js.h"
#include "json_cpp.h"

#include <QLatin1String>
#include <QJsonValue>
#include <QString>
#include <QtGlobal>

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <utility>

namespace zcall::media_internal {

constexpr int kInitRetryMs = 1000;
constexpr int kInitTries = 3;
constexpr int kVideoBurst = 8;
constexpr int kShareBurst = 6;
constexpr std::size_t kMaxVOutQueue = 240;
constexpr std::size_t kMaxShareQueue = 240;
constexpr double kVideoTxLogMs = 5000;

inline bool envIs(const char* name, const char* value) { return qEnvironmentVariable(name) == QLatin1String(value); }

inline int groupPingMs() {
    const QString v = qEnvironmentVariable("ZCALL_GROUP_PING_MS");
    const double d = js::number(QJsonValue(v));
    return v.isEmpty() || !std::isfinite(d) || d <= 0 ? 5000 : int(d);
}

inline uint32_t u32mod(double v) { return js::toUint32(v); }

inline std::optional<std::pair<int, int>> sizeOf(int res) {
    switch (res) {
    case 240: return std::make_pair(426, 240);
    case 360: return std::make_pair(640, 360);
    case 480: return std::make_pair(848, 480);
    case 720: return std::make_pair(1280, 720);
    default: return std::nullopt;
    }
}

}
