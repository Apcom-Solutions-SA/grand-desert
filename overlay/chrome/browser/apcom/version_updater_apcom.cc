// Copyright 2026 apcom solutions SA
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.
//
// État des mises à jour dans « À propos de Grand-Désert ».

#include <memory>
#include <string>

#include "base/callback_list.h"
#include "base/functional/bind.h"
#include "base/strings/utf_string_conversions.h"
#include "chrome/browser/apcom/update_service.h"
#include "chrome/browser/ui/webui/help/version_updater.h"

namespace {

class VersionUpdaterApcom : public VersionUpdater {
 public:
  VersionUpdaterApcom() = default;
  VersionUpdaterApcom(const VersionUpdaterApcom&) = delete;
  VersionUpdaterApcom& operator=(const VersionUpdaterApcom&) = delete;
  ~VersionUpdaterApcom() override = default;

  void CheckForUpdate(StatusCallback callback, PromoteCallback) override {
    callback_ = std::move(callback);
    apcom::UpdateService* service = apcom::UpdateService::Get();
    subscription_ = service->AddObserver(base::BindRepeating(
        &VersionUpdaterApcom::Report, base::Unretained(this)));
    service->Check();
    Report();
  }

 private:
  // La page affiche le message tel quel ; `version` porte le libellé du bouton.
  void Report() {
    const apcom::UpdateService* service = apcom::UpdateService::Get();
    callback_.Run(DISABLED, 0, false, false,
                  base::UTF16ToUTF8(service->GetActionLabel()), 0,
                  service->GetMessage());
  }

  StatusCallback callback_;
  base::CallbackListSubscription subscription_;
};

}  // namespace

// static
std::unique_ptr<VersionUpdater> VersionUpdater::Create(content::WebContents*) {
  return std::make_unique<VersionUpdaterApcom>();
}
