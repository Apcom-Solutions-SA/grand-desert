// Copyright 2026 apcom solutions SA
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#ifndef CHROME_COMMON_APCOM_UPDATE_CONFIG_H_
#define CHROME_COMMON_APCOM_UPDATE_CONFIG_H_

#include <string_view>

#include "base/containers/span.h"

namespace apcom {

// Adresse du fichier de mise à jour signé.
std::string_view GetUpdateUrl();
// Début obligatoire de toute adresse citée par ce fichier.
std::string_view GetReleaseUrlPrefix();
// Clés publiques Ed25519 acceptées, en base64.
base::span<const std::string_view> GetUpdateKeys();

}  // namespace apcom

#endif  // CHROME_COMMON_APCOM_UPDATE_CONFIG_H_
