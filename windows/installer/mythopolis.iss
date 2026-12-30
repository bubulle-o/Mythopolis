; L'INSTALLATEUR DE MYTHOPOLIS (recette pour l'outil gratuit Inno Setup)
;
; Pour fabriquer une nouvelle version :
;   1. augmenter « version » dans pubspec.yaml ;
;   2. flutter build windows ;
;   3. ouvrir ce fichier avec Inno Setup, puis Build > Compile.
; Résultat : build\installer\Mythopolis-installation-<version>.exe
;
; Les données (textes, images) sont dans un autre dossier, AppData\Roaming :
; ni une mise à jour, ni une désinstallation n'y touche.

; Le dossier de la version finale, fabriquée par « flutter build windows »
#define Release "..\..\build\windows\x64\runner\Release"

; Sans ces fichiers, l'appli ne s'ouvrirait pas chez tout le monde : on arrête
#if !FileExists(AddBackslash(SourcePath) + Release + "\mythopolis.exe")
  #error Lance d'abord « flutter build windows »
#endif
#if !FileExists(AddBackslash(SourcePath) + Release + "\vcruntime140.dll")
  #error Les fichiers Visual C++ manquent (voir windows\CMakeLists.txt)
#endif

; La version, lue dans l'appli : « 1.0.0.1 » sans le dernier nombre
#define Version RemoveFileExt(GetVersionNumbersString(AddBackslash(SourcePath) + Release + "\mythopolis.exe"))

[Setup]
; Ne JAMAIS changer AppId : c'est lui qui dit à Windows qu'une nouvelle
; version remplace l'ancienne
AppId={{7E0B6C52-3B0F-4D0E-9C61-5A4F1D8E2B97}
AppName=Mythopolis
AppVersion={#Version}
AppVerName=Mythopolis {#Version}
; Installée pour l'utilisateur seulement : pas de mot de passe administrateur
PrivilegesRequired=lowest
DefaultDirName={autopf}\Mythopolis
DisableProgramGroupPage=yes
; Windows 10 ou plus récent, 64 bits
MinVersion=10.0
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; L'appli ouverte bloque l'installation : il faut la fermer d'abord (le même
; « verrou » que dans windows\runner\main.cpp)
AppMutex=Mythopolis_une_seule_fenetre
OutputDir=..\..\build\installer
OutputBaseFilename=Mythopolis-installation-{#Version}
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\mythopolis.exe
WizardStyle=modern
Compression=lzma2
SolidCompression=yes

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"

[InstallDelete]
; Mise à jour : les images de l'ancienne version partent d'abord
Type: filesandordirs; Name: "{app}\data\flutter_assets"

[Files]
Source: "{#Release}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Mythopolis"; Filename: "{app}\mythopolis.exe"
Name: "{autodesktop}\Mythopolis"; Filename: "{app}\mythopolis.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\mythopolis.exe"; Description: "{cm:LaunchProgram,Mythopolis}"; Flags: nowait postinstall skipifsilent
