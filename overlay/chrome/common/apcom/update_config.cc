// Copyright 2026 apcom solutions SA
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#include "chrome/common/apcom/update_config.h"

namespace apcom {

namespace {
constexpr std::string_view kKeys[] = {GRAND_DESERT_UPDATE_KEY};
}

std::string_view GetUpdateUrl() {
  return GRAND_DESERT_UPDATE_URL;
}

std::string_view GetReleaseUrlPrefix() {
  return GRAND_DESERT_RELEASE_URL;
}

base::span<const std::string_view> GetUpdateKeys() {
  return kKeys;
}

}  // namespace apcom
