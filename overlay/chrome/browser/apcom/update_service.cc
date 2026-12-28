// Copyright 2026 apcom solutions SA
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#include "chrome/browser/apcom/update_service.h"

#include <array>
#include <utility>
#include <vector>

#include "base/command_line.h"
#include "base/environment.h"
#include "base/files/file.h"
#include "base/files/file_util.h"
#include "base/functional/bind.h"
#include "base/path_service.h"
#include "base/process/launch.h"
#include "base/process/process.h"
#include "base/process/process_handle.h"
#include "base/strings/strcat.h"
#include "base/strings/string_number_conversions.h"
#include "base/strings/utf_string_conversions.h"
#include "base/task/sequenced_task_runner.h"
#include "base/task/thread_pool.h"
#include "base/time/time.h"
#include "build/build_config.h"
#include "chrome/browser/browser_process.h"
#include "chrome/browser/devtools/global_confirm_info_bar.h"
#include "chrome/browser/headless/headless_mode_util.h"
#include "chrome/browser/lifetime/application_lifetime.h"
#include "chrome/browser/platform_util.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/profiles/profile_manager.h"
#include "chrome/browser/ui/navigator/browser_navigator.h"
#include "chrome/browser/ui/navigator/browser_navigator_params.h"
#include "chrome/common/apcom/grand_desert_version.h"
#include "chrome/common/apcom/update_config.h"
#include "chrome/common/chrome_paths.h"
#include "chrome/common/chrome_switches.h"
#include "components/infobars/core/confirm_infobar_delegate.h"
#include "components/prefs/pref_registry_simple.h"
#include "components/prefs/pref_service.h"
#include "crypto/hash.h"
#include "net/base/load_flags.h"
#include "net/traffic_annotation/network_traffic_annotation.h"
#include "services/network/public/cpp/resource_request.h"
#include "services/network/public/cpp/shared_url_loader_factory.h"
#include "services/network/public/cpp/simple_url_loader.h"
#include "services/network/public/mojom/fetch_api.mojom.h"

namespace apcom {

namespace {

constexpr char kLastCheckPref[] = "apcom.update.last_check";
// Dossier du dernier installateur lancé, à supprimer au démarrage suivant.
constexpr char kLeftoverPref[] = "apcom.update.leftover";

constexpr base::TimeDelta kPeriod = base::Hours(24);
constexpr base::TimeDelta kFirstDelay = base::Seconds(15);
constexpr size_t kMaxManifestSize = 64 * 1024;

constexpr net::NetworkTrafficAnnotationTag kTrafficAnnotation =
    net::DefineNetworkTrafficAnnotation("grand_desert_update", R"(
        semantics {
          sender: "Mises à jour de Grand-Désert"
          description:
            "Lit le fichier signé qui décrit la dernière version, puis "
            "télécharge l'installateur à la demande de l'utilisateur."
          trigger: "Une fois par jour, et à l'ouverture de « À propos »."
          data: "Aucune donnée de l'utilisateur."
          destination: OTHER
          destination_other: "grand-desert.ch et la page des versions."
        }
        policy {
          cookies_allowed: NO
          setting: "Paramètres, « À propos de Grand-Désert »."
          policy_exception_justification: "Réglable par l'utilisateur."
        })");

#if BUILDFLAG(IS_LINUX)
// Chemin de l'AppImage en cours, vide pour le paquet .deb. Une autre AppImage
// qui aurait lancé le navigateur laisse aussi ces variables : l'exécutable doit
// se trouver dans le dossier annoncé.
base::FilePath GetAppImage() {
  auto env = base::Environment::Create();
  const base::FilePath folder(env->GetVar("APPDIR").value_or(std::string()));
  base::FilePath exe;
  if (folder.empty() || !base::PathService::Get(base::FILE_EXE, &exe) ||
      !folder.IsParent(exe)) {
    return base::FilePath();
  }
  return base::FilePath(env->GetVar("APPIMAGE").value_or(std::string()));
}
#endif

std::string GetPlatform() {
#if BUILDFLAG(IS_WIN)
  return "windows-x64";
#else
  return GetAppImage().empty() ? "linux-deb" : "linux-appimage";
#endif
}

std::unique_ptr<network::SimpleURLLoader> CreateLoader(const GURL& url,
                                                       bool follow_redirects) {
  auto request = std::make_unique<network::ResourceRequest>();
  request->url = url;
  request->load_flags = net::LOAD_DISABLE_CACHE;
  request->credentials_mode = network::mojom::CredentialsMode::kOmit;
  if (!follow_redirects) {
    request->redirect_mode = network::mojom::RedirectMode::kError;
  }
  return network::SimpleURLLoader::Create(std::move(request),
                                          kTrafficAnnotation);
}

network::mojom::URLLoaderFactory* GetFactory() {
  return g_browser_process->shared_url_loader_factory().get();
}

// Dossier où écrire la mise à jour. Vide en cas d'échec.
base::FilePath PrepareFolder() {
  base::FilePath folder;
#if BUILDFLAG(IS_WIN)
  if (!base::CreateNewTempDirectory(FILE_PATH_LITERAL("grand-desert-"),
                                    &folder)) {
    return base::FilePath();
  }
#else
  const base::FilePath image = GetAppImage();
  if (!image.empty()) {
    // Même dossier : le remplacement final est un simple renommage.
    folder = image.DirName();
  } else if (!base::PathService::Get(chrome::DIR_DEFAULT_DOWNLOADS, &folder) ||
             !base::CreateDirectory(folder)) {
    return base::FilePath();
  }
#endif
  return base::PathIsWritable(folder) ? folder : base::FilePath();
}

bool HasExpectedContent(const base::FilePath& path,
                        const UpdateManifest& manifest) {
  base::File file(path, base::File::FLAG_OPEN | base::File::FLAG_READ);
  if (!file.IsValid() || file.GetLength() != manifest.size) {
    return false;
  }
  std::array<uint8_t, crypto::hash::kSha256Size> digest;
  return crypto::hash::HashFile(crypto::hash::kSha256, &file, digest) &&
         digest == manifest.sha256;
}

// Contrôle le fichier reçu et lui donne son nom définitif. Rend un chemin vide,
// fichier supprimé, si le contenu n'est pas celui qu'apcom a signé.
base::FilePath VerifyDownload(const base::FilePath& path,
                              const UpdateManifest& manifest) {
  if (!HasExpectedContent(path, manifest)) {
#if BUILDFLAG(IS_WIN)
    base::DeletePathRecursively(path.DirName());
#else
    base::DeleteFile(path);
#endif
    return base::FilePath();
  }
#if BUILDFLAG(IS_WIN)
  return path;
#else
  if (!GetAppImage().empty()) {
    if (!base::SetPosixFilePermissions(path, 0755)) {
      base::DeleteFile(path);
      return base::FilePath();
    }
    return path;
  }
  const base::FilePath target =
      base::GetUniquePath(path.DirName().AppendASCII(base::StrCat(
          {"Grand-Desert-", manifest.version, "-linux-amd64.deb"})));
  if (target.empty() || !base::Move(path, target)) {
    base::DeleteFile(path);
    return base::FilePath();
  }
  // apt lit le paquet avec un compte à part.
  base::SetPosixFilePermissions(target, 0644);
  return target;
#endif
}

// Lance l'installation, qui attend la fermeture du navigateur puis le rouvre.
bool StartInstaller(const base::FilePath& path, const UpdateManifest& manifest) {
  // Nouveau contrôle : le fichier a pu changer depuis le téléchargement.
  if (!HasExpectedContent(path, manifest)) {
    return false;
  }
  const std::string pid = base::NumberToString(base::GetCurrentProcId());
#if BUILDFLAG(IS_WIN)
  base::CommandLine command(path);
  command.AppendArg("/S");
  command.AppendArg("/PID=" + pid);
  return base::LaunchProcess(command, base::LaunchOptions()).IsValid();
#else
  const base::FilePath image = GetAppImage();
  if (!base::ReplaceFile(path, image, nullptr)) {
    return false;
  }
  // L'AppImage ouverte garde son ancien contenu jusqu'à sa fermeture.
  const std::vector<std::string> command = {
      "/bin/sh", "-c",
      "i=0; while kill -0 \"$1\" 2>/dev/null; do i=$((i+1)); "
      "[ $i -gt 240 ] && exit 1; sleep 0.5; done; exec \"$2\"",
      "sh", pid, image.value()};
  base::LaunchOptions options;
  options.new_process_group = true;
  // Sans cela, fusermount ne peut pas monter la nouvelle AppImage.
  options.allow_new_privs = true;
  return base::LaunchProcess(command, options).IsValid();
#endif
}

class UpdateBarDelegate : public ConfirmInfoBarDelegate {
 public:
  explicit UpdateBarDelegate(UpdateService* service)
      : message_(service->GetMessage()),
        action_(service->GetActionLabel()),
        ready_(service->state() == UpdateService::State::kReady) {}

  InfoBarIdentifier GetIdentifier() const override {
    return GRAND_DESERT_UPDATE_INFOBAR_DELEGATE;
  }
  std::u16string GetMessageText() const override { return message_; }
  int GetButtons() const override { return BUTTON_OK | BUTTON_CANCEL; }
  std::u16string GetButtonLabel(InfoBarButton button) const override {
    if (button == BUTTON_OK) {
      return action_;
    }
    return ready_ ? u"Plus tard" : u"Nouveautés";
  }
  bool ShouldExpire(const NavigationDetails& details) const override {
    return false;
  }
  bool Accept() override {
    // L'étape suivante ferme cet avis : la lancer une fois sorti d'ici.
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce([] { UpdateService::Get()->Advance(); }));
    return true;
  }
  bool Cancel() override {
    if (!ready_) {
      base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
          FROM_HERE, base::BindOnce([] { UpdateService::Get()->OpenNotes(); }));
    }
    return true;
  }

 private:
  const std::u16string message_;
  const std::u16string action_;
  const bool ready_;
};

}  // namespace

// static
UpdateService* UpdateService::Get() {
  static base::NoDestructor<UpdateService> instance;
  return instance.get();
}

// static
void UpdateService::RegisterLocalStatePrefs(PrefRegistrySimple* registry) {
  registry->RegisterBooleanPref(kUpdateEnabledPref, true);
  registry->RegisterTimePref(kLastCheckPref, base::Time());
  registry->RegisterFilePathPref(kLeftoverPref, base::FilePath());
}

UpdateService::UpdateService() = default;
UpdateService::~UpdateService() = default;

void UpdateService::Start() {
  if (headless::IsHeadlessMode() ||
      base::CommandLine::ForCurrentProcess()->HasSwitch(
          switches::kDisableBackgroundNetworking)) {
    return;
  }
  // Un relevé horaire de l'échéance suit aussi les mises en veille.
  timer_.Start(FROM_HERE, kFirstDelay,
               base::BindRepeating(&UpdateService::CheckIfDue,
                                   base::Unretained(this)));
}

void UpdateService::CheckIfDue() {
  timer_.Start(FROM_HERE, base::Hours(1),
               base::BindRepeating(&UpdateService::CheckIfDue,
                                   base::Unretained(this)));
  // Pas dès le démarrage : l'installateur qui a rouvert le navigateur tourne
  // encore, et son fichier ne peut pas être supprimé.
  PrefService* prefs = g_browser_process->local_state();
  const base::FilePath leftover = prefs->GetFilePath(kLeftoverPref);
  if (!leftover.empty()) {
    prefs->ClearPref(kLeftoverPref);
    base::ThreadPool::PostTask(
        FROM_HERE, {base::MayBlock(), base::TaskPriority::BEST_EFFORT},
        base::GetDeletePathRecursivelyCallback(leftover));
  }
  const base::TimeDelta age =
      base::Time::Now() - prefs->GetTime(kLastCheckPref);
  // Un âge négatif signale une horloge remise à l'heure.
  if (age >= kPeriod || age.is_negative()) {
    Check();
  }
}

void UpdateService::Check() {
  if (state_ != State::kIdle && state_ != State::kDisabled &&
      state_ != State::kUpToDate && state_ != State::kUnreachable) {
    return;
  }
  if (!g_browser_process->local_state()->GetBoolean(kUpdateEnabledPref)) {
    SetState(State::kDisabled);
    return;
  }
  SetState(State::kChecking);
  loader_ = CreateLoader(GURL(GetUpdateUrl()), /*follow_redirects=*/false);
  loader_->SetTimeoutDuration(base::Seconds(30));
  loader_->DownloadToString(GetFactory(),
                            base::BindOnce(&UpdateService::OnManifest,
                                           base::Unretained(this)),
                            kMaxManifestSize);
}

void UpdateService::OnManifest(std::optional<std::string> body) {
  loader_.reset();
  std::optional<UpdateManifest> manifest;
  if (body) {
    manifest = ParseUpdateManifest(*body, GetPlatform(), GetUpdateKeys());
  }
  if (!manifest) {
    // Panne, fichier absent ou signature refusée : rien de nouveau, en silence.
    SetState(State::kUnreachable);
    return;
  }
  PrefService* prefs = g_browser_process->local_state();
  if (!IsNewerVersion(manifest->version, base::UTF16ToASCII(kGrandDesertVersion))) {
    prefs->SetTime(kLastCheckPref, base::Time::Now());
    SetState(State::kUpToDate);
    return;
  }
  // Échéance effacée : l'avis revient au prochain démarrage.
  prefs->ClearPref(kLastCheckPref);
  manifest_ = std::move(manifest);
  timer_.Stop();
  SetState(State::kAvailable);
  ShowBar();
}

void UpdateService::Advance() {
  switch (state_) {
    case State::kAvailable:
    case State::kFailed:
      Download();
      return;
    case State::kReady:
      Install();
      return;
    default:
      return;
  }
}

void UpdateService::OpenNotes() {
  Profile* profile = ProfileManager::GetLastUsedProfileIfLoaded();
  if (!profile || !manifest_) {
    return;
  }
  NavigateParams params(profile, manifest_->notes_url,
                        ui::PAGE_TRANSITION_LINK);
  params.disposition = ui::mojom::WindowOpenDisposition::kNewForegroundTab;
  Navigate(&params);
}

void UpdateService::Download() {
  if (bar_) {
    bar_->Close();
  }
  percent_ = 0;
  SetState(State::kDownloading);
  base::ThreadPool::PostTaskAndReplyWithResult(
      FROM_HERE, {base::MayBlock(), base::TaskPriority::USER_VISIBLE},
      base::BindOnce(&PrepareFolder),
      base::BindOnce(&UpdateService::OnDownloadFolder,
                     base::Unretained(this)));
}

void UpdateService::OnDownloadFolder(base::FilePath folder) {
  if (folder.empty()) {
    SetState(State::kFailed);
    ShowBar();
    return;
  }
#if BUILDFLAG(IS_WIN)
  const base::FilePath path = folder.AppendASCII(
      base::StrCat({"Grand-Desert-", manifest_->version, "-windows-x64.exe"}));
#else
  const base::FilePath path = folder.AppendASCII(
      base::StrCat({".grand-desert-", manifest_->version, ".partiel"}));
#endif
  loader_ = CreateLoader(manifest_->url, /*follow_redirects=*/true);
  loader_->SetOnDownloadProgressCallback(base::BindRepeating(
      &UpdateService::OnDownloadProgress, base::Unretained(this)));
  loader_->DownloadToFile(
      GetFactory(),
      base::BindOnce(&UpdateService::OnDownloaded, base::Unretained(this)),
      path, manifest_->size);
}

void UpdateService::OnDownloadProgress(uint64_t current) {
  const int percent = static_cast<int>(current * 100 / manifest_->size);
  if (percent != percent_) {
    percent_ = percent;
    observers_.Notify();
  }
}

void UpdateService::OnDownloaded(base::FilePath path) {
  loader_.reset();
  if (path.empty()) {
    SetState(State::kFailed);
    ShowBar();
    return;
  }
  base::ThreadPool::PostTaskAndReplyWithResult(
      FROM_HERE, {base::MayBlock(), base::TaskPriority::USER_VISIBLE},
      base::BindOnce(&VerifyDownload, path, *manifest_),
      base::BindOnce(&UpdateService::OnVerified, base::Unretained(this)));
}

void UpdateService::OnVerified(base::FilePath path) {
  file_ = std::move(path);
  SetState(file_.empty() ? State::kFailed : State::kReady);
  ShowBar();
}

void UpdateService::Install() {
  if (bar_) {
    bar_->Close();
  }
  if (GetPlatform() == "linux-deb") {
    // L'installation d'un paquet demande les droits du système.
    if (Profile* profile = ProfileManager::GetLastUsedProfileIfLoaded()) {
      platform_util::ShowItemInFolder(profile, file_);
    }
    return;
  }
  base::ThreadPool::PostTaskAndReplyWithResult(
      FROM_HERE,
      {base::MayBlock(), base::TaskPriority::USER_BLOCKING,
       base::TaskShutdownBehavior::BLOCK_SHUTDOWN},
      base::BindOnce(&StartInstaller, file_, *manifest_),
      base::BindOnce(&UpdateService::OnInstallerStarted,
                     base::Unretained(this)));
}

void UpdateService::OnInstallerStarted(bool started) {
  if (!started) {
    SetState(State::kFailed);
    ShowBar();
    return;
  }
#if BUILDFLAG(IS_WIN)
  g_browser_process->local_state()->SetFilePath(kLeftoverPref,
                                                file_.DirName());
#endif
  chrome::AttemptExit();
}

std::u16string UpdateService::GetMessage() const {
  const std::u16string version =
      manifest_ ? base::ASCIIToUTF16(manifest_->version) : std::u16string();
  switch (state_) {
    case State::kIdle:
      return std::u16string();
    case State::kDisabled:
      return u"Recherche de mises à jour désactivée.";
    case State::kChecking:
      return u"Recherche de mises à jour…";
    case State::kUpToDate:
      return u"Grand-Désert est à jour.";
    case State::kUnreachable:
      return u"Impossible de rechercher les mises à jour pour le moment.";
    case State::kAvailable:
      return base::StrCat({u"Grand-Désert ", version, u" est disponible."});
    case State::kDownloading:
      return base::StrCat({u"Téléchargement de Grand-Désert ", version, u" : ",
                           base::NumberToString16(percent_), u" %"});
    case State::kReady:
      if (GetPlatform() == "linux-deb") {
        return base::StrCat({u"Grand-Désert ", version,
                             u" est téléchargé et vérifié. Fermez le "
                             u"navigateur, puis installez le paquet."});
      }
      return base::StrCat({u"Grand-Désert ", version,
                           u" est prêt. Le navigateur se ferme, puis se "
                           u"rouvre. Vos onglets se ferment."});
    case State::kFailed:
      return base::StrCat({u"La mise à jour vers Grand-Désert ", version,
                           u" a échoué. Rien n'a été installé."});
  }
}

std::u16string UpdateService::GetActionLabel() const {
  switch (state_) {
    case State::kAvailable:
      return u"Mettre à jour";
    case State::kReady:
      return GetPlatform() == "linux-deb" ? u"Afficher le fichier"
                                          : u"Installer";
    case State::kFailed:
      return u"Réessayer";
    default:
      return std::u16string();
  }
}

base::CallbackListSubscription UpdateService::AddObserver(
    base::RepeatingClosure callback) {
  return observers_.Add(std::move(callback));
}

void UpdateService::SetState(State state) {
  state_ = state;
  observers_.Notify();
}

void UpdateService::ShowBar() {
  if (bar_) {
    bar_->Close();
  }
  bar_ = GlobalConfirmInfoBar::Show(std::make_unique<UpdateBarDelegate>(this))
             ->GetWeakPtr();
}

}  // namespace apcom
