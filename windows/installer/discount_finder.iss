; Інсталятор Windows (Inno Setup 6). Збирає GitHub Actions:
;   iscc /DAppVersion=1.0.0 windows\installer\discount_finder.iss
; Ставить програму для поточного користувача (без прав адміністратора)
; у %LOCALAPPDATA%\Programs. Дані користувача (%APPDATA%\ua.discountfinder)
; інсталятор не чіпає ні при оновленні, ні при видаленні.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
; Не змінювати AppId: за ним Windows упізнає програму при оновленні.
AppId={{6B0E6C3A-2F55-4C7E-9B7A-D1F0A5E3C914}
AppName=Вигідна покупка
AppVersion={#AppVersion}
AppVerName=Вигідна покупка {#AppVersion}
AppPublisher=nedosika66
DefaultDirName={localappdata}\Programs\Vyhidna Pokupka
DefaultGroupName=Вигідна покупка
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
OutputDir=..\..\build\installer
OutputBaseFilename=VyhidnaPokupka-Setup-{#AppVersion}
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\discount_finder.exe
UninstallDisplayName=Вигідна покупка
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; Під час оновлення закрити запущену програму.
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "uk"; MessagesFile: "compiler:Languages\Ukrainian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Вигідна покупка"; Filename: "{app}\discount_finder.exe"
Name: "{autodesktop}\Вигідна покупка"; Filename: "{app}\discount_finder.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\discount_finder.exe"; Description: "{cm:LaunchProgram,Вигідна покупка}"; Flags: nowait postinstall skipifsilent
