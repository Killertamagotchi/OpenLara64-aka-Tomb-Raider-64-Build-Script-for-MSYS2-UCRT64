# OpenLara64 (Tomb Raider 64) – Build Script for MSYS2 / UCRT64

<img width="1220" height="768" alt="TR64" src="https://github.com/user-attachments/assets/8869e3a0-2bfa-4c1b-848f-ed0577ab7a3a" />

[🇬🇧 English](#english) | [🇩🇪 Deutsch](#deutsch)

---

## English

An automated build script for **MSYS2 / UCRT64** on Windows that downloads all required source repositories, compiles **OpenLara64** (Tomb Raider for the Nintendo 64), and builds the playable ROM.

### Included Files

* `Run_build-openlara64-msys2_EN.bat` – Windows batch launcher (English)
* `build-openlara64-msys2_EN.sh` – MSYS2/UCRT64 shell build script (English)
* `Run_build-openlara64-msys2_DE.bat` – Windows batch launcher (German)
* `build-openlara64-msys2_DE.sh` – MSYS2/UCRT64 shell build script (German)

### Prerequisites

* **Windows** (64-bit)
* **[MSYS2](https://msys2.org "MSYS2 official website")** installed (default path `C:\msys64` is recommended)

### Providing the Game Files & Usage

All required code repositories and toolchains are downloaded automatically by the script. However, to build the ROM, you must provide the **original Tomb Raider game files (DOS/Windows or PS1 version)**   
For the **Unfinished Business** add-on, the files `egypt.phd`, `cat.phd`, `end.phd`, and `end2.phd` must be copied from the DATA folder on the add-on CD.  
using one of the following two methods:

* **Option 1 – Automatic Download via URL:**  
  Open `build-openlara64-msys2_EN.sh` in a text editor before starting and enter a direct download URL to a `.tar.gz` archive containing your game files (DOS/Win or PS1 version) at the top of the script.
* **Option 2 – Search for a Steam or GOG installation:**  
The system searches the registry for a Steam or GOG installation and then copies the required data.  
* **Option 3 – Manual Copy during Build:**  
  Leave the download URL empty and start the build by double-clicking **`Run_build-openlara64-msys2_EN.bat`**. As soon as the compilation process pauses at the corresponding prompt, copy your game files (DOS/Win or PS1 version) into the **`gamedata`** folder and press **Enter** to continue.

### Sources & Credits
This script automatically clones and builds the following upstream projects:

* **[LibDragon](https://github.com/n64brew/libdragon.git)**
* **[tiny3D](https://github.com/HailToDodongo/tiny3d.git)**
* **[OpenLara64](https://github.com/daevangelion/OpenLara64.git)**

*Disclaimer: This repository only contains build scripts and does not include any copyrighted game assets or ROMs. You must legally own the original game files.*

---

## Deutsch

Ein automatisiertes Build-Skript für **MSYS2 / UCRT64** unter Windows, das alle benötigten Quellcode-Repositories automatisch herunterlädt, **OpenLara64** (Tomb Raider für den Nintendo 64) kompiliert und die spielbare ROM erstellt.

### Enthaltene Dateien

* `Run_build-openlara64-msys2_DE.bat` – Windows-Batch-Starter (Deutsch)
* `build-openlara64-msys2_DE.sh` – MSYS2/UCRT64-Shell-Build-Skript (Deutsch)
* `Run_build-openlara64-msys2_EN.bat` – Windows-Batch-Starter (Englisch)
* `build-openlara64-msys2_EN.sh` – MSYS2/UCRT64-Shell-Build-Skript (Englisch)


### Voraussetzungen

* **Windows** (64-Bit)
* Installiertes **[MSYS2](https://msys2.org "MSYS2 offizielle Webseite")** (Standardpfad `C:\msys64` wird empfohlen)

### Spieldateien bereitstellen & Verwendung

Alle benötigten Code-Repositories und Toolchains werden vom Skript vollautomatisch heruntergeladen. Für die Erstellung der ROM werden jedoch die **originalen Tomb Raider-Spieldateien (DOS/Windows- oder PS1-Version)** benötigt.   
Für das AddON **Unfinished Business** müssen die Dateien `egypt.phd`, `cat.phd`, `end.phd`, `end2.phd` aus dem Ordner DATA von der AddON CD kopiert werden.   
Hierfür gibt es zwei Möglichkeiten:

* **Möglichkeit 1 – Automatischer Download per URL:**  
  Öffne `build-openlara64-msys2_DE.sh` vor dem Start in einem Texteditor und trage ganz am Anfang des Skripts eine Download-URL mit Direktlink zu einer `.tar.gz`-Datei ein, die deine Spieldateien (DOS/Win- oder PS1-Version) enthält.
* **Möglichkeit 2 – Suche nach einer Steam oder GOG Instalation:**  
  Es wird nach einer Steam oder GOG Instalation in der Registry gesucht und anschließend die benötigten Daten kopiert.     
* **Möglichkeit 3 – Manuelles Kopieren während des Builds:**  
  Lasse die Download-URL im Skript leer und starte den Vorgang per Doppelklick auf **`Run_build-openlara64-msys2_DE.bat`**. Sobald der Kompilierungsvorgang an der entsprechenden Stelle pausiert und dich dazu auffordert, kopiere deine Spieldateien (DOS/Win- oder PS1-Version) in den Ordner **`gamedata`** und bestätige anschließend mit **Enter**.

### Quellen & Verwendete Projekte
Dieses Skript klont und kompiliert automatisch die folgenden zugrunde liegenden Projekte:

* **[LibDragon](https://github.com/n64brew/libdragon.git)**
* **[tiny3D](https://github.com/HailToDodongo/tiny3d.git)**
* **[OpenLara64](https://github.com/daevangelion/OpenLara64.git)**

*Rechtlicher Hinweis: Dieses Repository enthält ausschließlich Build-Skripte und keine urheberrechtlich geschützten Spieldateien oder fertigen ROMs.*
