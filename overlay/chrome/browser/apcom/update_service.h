// Copyright 2026 apcom solutions SA
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#ifndef CHROME_BROWSER_APCOM_UPDATE_SERVICE_H_
#define CHROME_BROWSER_APCOM_UPDATE_SERVICE_H_

#include <stdint.h>

#include <memory>
#include <optional>
#include <string>

#include "base/callback_list.h"
#include "base/files/file_path.h"
#include "base/memory/weak_ptr.h"
#include "base/no_destructor.h"
#include "base/timer/timer.h"
#include "chrome/browser/apcom/update_manifest.h"

class GlobalConfirmInfoBar;
class PrefRegistrySimple;

namespace network {
class SimpleURLLoader;
}

namespace apcom {

inline constexpr char kUpdateEnabledPref[] = "apcom.update.enabled";

// Mises à jour de Grand-Désert. Lit une fois par jour un fichier signé par
// apcom, avertit l'utilisateur, puis télécharge et installe à sa demande.
// Ni identifiant ni cookie. Fil d'interface uniquement.
class UpdateService {
 public:
  enum class State {
    kIdle,
    kDisabled,
    kChecking,
    kUpToDate,
    kUnreachable,
    kAvailable,
    kDownloading,
    kReady,
    kFailed,
  };

  static UpdateService* Get();
  static void RegisterLocalStatePrefs(PrefRegistrySimple* registry);

  UpdateService(const UpdateService&) = delete;
  UpdateService& operator=(const UpdateService&) = delete;

  // Au démarrage du navigateur.
  void Start();
  // Interroge le site, sauf recherche coupée ou opération en cours.
  void Check();
  // Étape suivante voulue par l'utilisateur : télécharger, puis installer.
  void Advance();
  void OpenNotes();

  State state() const { return state_; }
  // Phrase affichée à l'utilisateur pour l'état courant.
  std::u16string GetMessage() const;
  // Libellé du bouton, vide si aucune action n'est possible.
  std::u16string GetActionLabel() const;

  base::CallbackListSubscription AddObserver(base::RepeatingClosure callback);

 private:
  friend class base::NoDestructor<UpdateService>;

  UpdateService();
  ~UpdateService();

  void CheckIfDue();
  void OnManifest(std::optional<std::string> body);
  void Download();
  void OnDownloadFolder(base::FilePath folder);
  void OnDownloadProgress(uint64_t current);
  void OnDownloaded(base::FilePath path);
  void OnVerified(base::FilePath path);
  void Install();
  void OnInstallerStarted(bool started);
  void SetState(State state);
  void ShowBar();

  State state_ = State::kIdle;
  int percent_ = 0;
  std::optional<UpdateManifest> manifest_;
  base::FilePath file_;
  std::unique_ptr<network::SimpleURLLoader> loader_;
  base::RepeatingTimer timer_;
  base::WeakPtr<GlobalConfirmInfoBar> bar_;
  base::RepeatingClosureList observers_;
  base::WeakPtrFactory<UpdateService> weak_factory_{this};
};

}  // namespace apcom

#endif  // CHROME_BROWSER_APCOM_UPDATE_SERVICE_H_
