// Copyright 2026 apcom solutions SA
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#include "chrome/browser/apcom/update_manifest.h"

#include <algorithm>
#include <vector>

#include "base/base64.h"
#include "base/containers/extend.h"
#include "base/containers/to_vector.h"
#include "base/json/json_reader.h"
#include "base/strings/string_number_conversions.h"
#include "base/strings/string_util.h"
#include "base/strings/string_view_util.h"
#include "base/values.h"
#include "base/version.h"
#include "chrome/common/apcom/update_config.h"
#include "crypto/keypair.h"
#include "crypto/sign.h"

namespace apcom {

namespace {

// Même préfixe que packaging/update/manifest.mjs, octet nul compris.
constexpr std::string_view kContext("grand-desert-update-manifest-v1\0", 32);
constexpr int64_t kMaxSize = 1024LL * 1024 * 1024;

bool IsReleaseUrl(const std::string& url) {
  const GURL parsed(url);
  return parsed.is_valid() && base::StartsWith(parsed.spec(), GetReleaseUrlPrefix());
}

bool IsSigned(base::span<const uint8_t> payload,
              base::span<const uint8_t> signature,
              base::span<const std::string_view> keys) {
  std::vector<uint8_t> message = base::ToVector(base::as_byte_span(kContext));
  base::Extend(message, payload);
  return std::ranges::any_of(keys, [&](std::string_view key) {
    const std::optional<std::vector<uint8_t>> raw = base::Base64Decode(key);
    if (!raw || raw->size() != 32) {
      return false;
    }
    return crypto::sign::Verify(
        crypto::sign::ED25519,
        crypto::keypair::PublicKey::FromEd25519PublicKey(
            base::span(*raw).first<32>()),
        message, signature);
  });
}

std::optional<base::Version> ParseVersion(std::string_view text) {
  base::Version version{std::string(text)};
  if (!version.IsValid() || version.components().size() != 3) {
    return std::nullopt;
  }
  return version;
}

}  // namespace

std::optional<UpdateManifest> ParseUpdateManifest(
    std::string_view json,
    std::string_view platform,
    base::span<const std::string_view> keys) {
  const std::optional<base::DictValue> envelope =
      base::JSONReader::ReadDict(json, base::JSON_PARSE_RFC);
  if (!envelope || envelope->FindInt("format") != 1) {
    return std::nullopt;
  }
  const std::string* payload64 = envelope->FindString("payload");
  const std::string* signature64 = envelope->FindString("signature");
  if (!payload64 || !signature64) {
    return std::nullopt;
  }
  const std::optional<std::vector<uint8_t>> payload =
      base::Base64Decode(*payload64);
  const std::optional<std::vector<uint8_t>> signature =
      base::Base64Decode(*signature64);
  if (!payload || !signature || !IsSigned(*payload, *signature, keys)) {
    return std::nullopt;
  }

  const std::optional<base::DictValue> content = base::JSONReader::ReadDict(
      base::as_string_view(*payload), base::JSON_PARSE_RFC);
  if (!content) {
    return std::nullopt;
  }
  const std::string* product = content->FindString("product");
  const std::string* channel = content->FindString("channel");
  const std::string* version = content->FindString("version");
  const std::string* notes = content->FindString("notes_url");
  const base::DictValue* platforms = content->FindDict("platforms");
  if (!product || *product != "grand-desert" || !channel ||
      *channel != "stable" || !version || !ParseVersion(*version) || !notes ||
      !IsReleaseUrl(*notes) || !platforms) {
    return std::nullopt;
  }
  const base::DictValue* file = platforms->FindDict(platform);
  if (!file) {
    return std::nullopt;
  }
  const std::string* url = file->FindString("url");
  const std::string* sha256 = file->FindString("sha256");
  // Un entier JSON de cette taille tient dans un double sans perte.
  const std::optional<double> size = file->FindDouble("size");
  UpdateManifest result;
  if (!url || !IsReleaseUrl(*url) || !sha256 || !size || *size < 1 ||
      *size > kMaxSize || !base::HexStringToSpan(*sha256, result.sha256)) {
    return std::nullopt;
  }
  result.version = *version;
  result.notes_url = GURL(*notes);
  result.url = GURL(*url);
  result.size = static_cast<int64_t>(*size);
  return result;
}

bool IsNewerVersion(std::string_view candidate, std::string_view current) {
  const std::optional<base::Version> a = ParseVersion(candidate);
  const std::optional<base::Version> b = ParseVersion(current);
  return a && b && a->CompareTo(*b) > 0;
}

}  // namespace apcom
