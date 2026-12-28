; grand-desert-setup.nsi — Assistant d'installation graphique « Grand-Désert » (Windows)
; -----------------------------------------------------------------------------
; Habille l'installateur natif Chromium (mini_installer.exe, corrigé) dans un
; assistant classique (bienvenue, licence, progression, fin avec lancement).
; Le navigateur installé est identique au mini_installer ; seule l'enveloppe
; d'installation change (expérience « habituelle » demandée par apcom).
;
; Pré-requis de compilation :
;   packaging/windows/stage/mini_installer.exe  (copié depuis out\Official)
;   makensis grand-desert-setup.nsi
; Produit : Installer-Grand-Desert.exe
; -----------------------------------------------------------------------------

Unicode true
SetCompressor /SOLID lzma

!define PRODUCT       "Grand-Désert"
!define PUBLISHER     "apcom solutions SA"
!define MINI          "stage\mini_installer.exe"
!define INSTALLED_EXE "$LOCALAPPDATA\GrandDesert\Application\chrome.exe"

Name "${PRODUCT}"
BrandingText "${PUBLISHER}"
OutFile "Installer-Grand-Desert.exe"
RequestExecutionLevel user          ; installation par utilisateur (comme Chrome)
ShowInstDetails show
!define MUI_ICON "assets\grand-desert.ico"
!define MUI_UNICON "assets\grand-desert.ico"

!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"

; --- Marque visuelle (bandeaux Grand-Désert) --------------------------------
!define MUI_WELCOMEFINISHPAGE_BITMAP "assets\welcome.bmp"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_BITMAP "assets\header.bmp"
!define MUI_HEADERIMAGE_RIGHT

; --- Pages de l'assistant ---------------------------------------------------
!define MUI_WELCOMEPAGE_TITLE "Installation de ${PRODUCT}"
!define MUI_WELCOMEPAGE_TEXT "Installation de ${PRODUCT}, navigateur web d'${PUBLISHER}.$\r$\n$\r$\nDans votre compte utilisateur, sans droits administrateur.$\r$\n$\r$\nFichier signé par apcom. Contrôle : grand-desert.ch/verifier$\r$\n$\r$\nCliquez sur Suivant."
!insertmacro MUI_PAGE_WELCOME

!insertmacro MUI_PAGE_LICENSE "license.txt"

!define MUI_PAGE_HEADER_TEXT "Installation"
!define MUI_PAGE_HEADER_SUBTEXT "Mise en place de ${PRODUCT} sur votre poste."
!insertmacro MUI_PAGE_INSTFILES

!define MUI_FINISHPAGE_TITLE "${PRODUCT} est installé"
!define MUI_FINISHPAGE_TEXT "${PRODUCT} a été installé sur votre ordinateur.$\r$\n$\r$\nCliquez sur Terminer pour fermer cet assistant."
!define MUI_FINISHPAGE_RUN "${INSTALLED_EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Lancer ${PRODUCT} maintenant"
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_LANGUAGE "French"

; --- Mise à jour depuis le navigateur : /S /PID=<processus> -----------------
; Attend la fin du navigateur, installe, puis le rouvre. Si l'utilisateur
; refuse la fermeture, abandon au bout de deux minutes, sans rien changer.
Var Pid

Function .onInit
  ${GetParameters} $0
  ClearErrors
  ${GetOptions} $0 "/PID=" $Pid
  ${If} ${Errors}
    StrCpy $Pid ""
    Return
  ${EndIf}
  ; 0x100000 : SYNCHRONIZE
  System::Call 'kernel32::OpenProcess(i 0x100000, i 0, i $Pid) p .r1'
  ${If} $1 P<> 0
    System::Call 'kernel32::WaitForSingleObject(p r1, i 120000) i .r2'
    System::Call 'kernel32::CloseHandle(p r1)'
    ${If} $2 <> 0
      SetErrorLevel 2
      Quit
    ${EndIf}
  ${EndIf}
FunctionEnd

Function Rouvrir
  ${If} $Pid != ""
    Exec '"${INSTALLED_EXE}"'
  ${EndIf}
FunctionEnd

; --- Section d'installation -------------------------------------------------
Section "Installer ${PRODUCT}"
  SetDetailsPrint both
  DetailPrint "Préparation de l'installateur..."
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File "${MINI}"

  DetailPrint "Installation de ${PRODUCT} en cours..."
  ; --do-not-launch-chrome : c'est la case « Lancer » de la page de fin qui décide.
  ExecWait '"$PLUGINSDIR\mini_installer.exe" --do-not-launch-chrome' $0
  DetailPrint "Code de retour de l'installateur : $0"

  ; mini_installer : 0 = succès. 19 = déjà à jour / réparé. Tout le reste = échec.
  ${If} $0 != 0
  ${AndIf} $0 != 19
    Delete "$PLUGINSDIR\mini_installer.exe"
    Call Rouvrir
    ; Une mise à jour affiche l'échec ; une installation silencieuse rend un code.
    ${If} $Pid != ""
      MessageBox MB_ICONSTOP "La mise à jour de ${PRODUCT} a échoué (code $0)."
    ${Else}
      MessageBox MB_ICONSTOP "L'installation de ${PRODUCT} a échoué (code $0).$\r$\nAucune modification durable n'a été conservée." /SD IDOK
    ${EndIf}
    SetErrorLevel 1
    Abort "Échec de l'installation (code $0)."
  ${EndIf}

  Delete "$PLUGINSDIR\mini_installer.exe"
  DetailPrint "${PRODUCT} est installé."
  Call Rouvrir
SectionEnd
