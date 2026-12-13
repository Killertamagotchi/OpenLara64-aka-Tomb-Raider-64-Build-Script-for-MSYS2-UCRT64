#!/usr/bin/env bash
export LANG="de_DE.UTF-8"
export LC_ALL="de_DE.UTF-8"
set -euo pipefail

# ==============================================================================
# KONFIGURATION (Hier deine Daten & URLs anpassen)
# ==============================================================================
# 1. libdragon & tiny3d Konfiguration
LIBDRAGON_REPO_URL="https://github.com/n64brew/libdragon.git"
LIBDRAGON_BRANCH="preview"
LIBDRAGON_DIR="libdragon"

TINY3D_REPO_URL="https://github.com/HailToDodongo/tiny3d.git"
TINY3D_BRANCH="main"
TINY3D_DIR="tiny3d"

INSTALL_PREFIX="/opt/libdragon"

# 2. OpenLara64 & Spieledaten Konfiguration
OPENLARA_REPO_URL="https://github.com/daevangelion/OpenLara64.git"
OPENLARA_DIR="OpenLara64"

# Download-URL zu deinem .tar.gz Archiv (muss den Ordner "gamedata" enthalten)
# Beispiel GAMEDATA_TAR_URL="https://deine-download-url.xyz/gamedata.tar.gz"
GAMEDATA_TAR_URL=""
# ==============================================================================

REBUILD_TOOLCHAIN=false
WITH_TINY3D=true
BUILD_UB="auto"

for arg in "$@"; do
    case "$arg" in
        --rebuild-toolchain) REBUILD_TOOLCHAIN=true ;;
        --no-tiny3d) WITH_TINY3D=false ;;
        --ub) BUILD_UB=true ;;
        --no-ub) BUILD_UB=false ;;
        -h|--help)
            echo "Verwendung: ./build_openlara64_all_in_one.sh [OPTIONEN]"
            echo ""
            echo "Optionen:"
            echo "  --rebuild-toolchain   Erzwingt das komplette Neukompilieren der MIPS64-Toolchain"
            echo "  --no-tiny3d           Überspringt das Klonen/Kompilieren von tiny3d"
            echo "  --ub                  Erzwingt den Build von Unfinished Business"
            echo "  --no-ub               Überspringt Unfinished Business (auch wenn Daten da sind)"
            echo "  -h, --help            Zeigt diese Hilfe an"
            exit 0
            ;;
        *)
            echo "Unbekannte Option: $arg (nutze --help für Hilfe)"
            exit 1
            ;;
    esac
done

if [[ "${MSYSTEM:-}" != "UCRT64" ]]; then
    echo "FEHLER: Bitte starte dieses Skript in der 'MSYS2 UCRT64'-Shell!"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ "$SCRIPT_DIR" == *" "* ]]; then
    echo "FEHLER: Der Pfad '$SCRIPT_DIR' enthält Leerzeichen!"
    echo "Bitte benenne den Ordner um (z. B. in 'TombRaider64') und starte erneut."
    exit 1
fi

JOBS="$(nproc)"

sync_repo() {
    local repo_url="$1" branch="$2" target_dir="$3" name="$4"
    if [[ ! -d "$target_dir" ]]; then
        echo "Ordner '$name' nicht gefunden. Klone Repository ($branch)..."
        git clone -b "$branch" "$repo_url" "$target_dir"
    else
        echo "Ordner '$name' gefunden. Prüfe auf Updates..."
        if [[ ! -d "$target_dir/.git" ]]; then
            echo "FEHLER: '$target_dir' existiert, ist aber kein Git-Repository!"
            exit 1
        fi
        git -C "$target_dir" fetch origin "$branch"
        local local_hash remote_hash
        local_hash=$(git -C "$target_dir" rev-parse HEAD)
        remote_hash=$(git -C "$target_dir" rev-parse "origin/$branch")
        if [[ "$local_hash" != "$remote_hash" ]]; then
            echo "Neue Version für '$name' gefunden! Aktualisiere..."
            git -C "$target_dir" reset --hard HEAD
            git -C "$target_dir" pull origin "$branch"
            git -C "$target_dir" submodule update --init --recursive
        else
            echo "'$name' ist bereits auf dem neuesten Stand ($local_hash)."
        fi
    fi
}

echo "=== [1/7] UCRT64-Pakete prüfen, installieren und aktualisieren ==="
PACKAGES=(
    base-devel
    git
    texinfo
    mingw-w64-ucrt-x86_64-curl
    mingw-w64-ucrt-x86_64-unzip
    mingw-w64-ucrt-x86_64-python
    util-linux
    mingw-w64-ucrt-x86_64-gcc
    mingw-w64-ucrt-x86_64-make
    mingw-w64-ucrt-x86_64-cmake
    mingw-w64-ucrt-x86_64-gmp
    mingw-w64-ucrt-x86_64-mpfr
    mingw-w64-ucrt-x86_64-mpc
    mingw-w64-ucrt-x86_64-isl
    mingw-w64-ucrt-x86_64-zlib
    mingw-w64-ucrt-x86_64-zstd
    mingw-w64-ucrt-x86_64-ffmpeg
    mingw-w64-ucrt-x86_64-7zip
)
pacman -Sy --needed --noconfirm "${PACKAGES[@]}" || true

echo "=== [2/7] Umgebungsvariablen (N64_INST) konfigurieren ==="
export N64_INST="$INSTALL_PREFIX"
export PATH="$N64_INST/bin:$PATH"
if ! grep -q "export N64_INST=" ~/.bashrc 2>/dev/null; then
    echo "export N64_INST=\"$INSTALL_PREFIX\"" >> ~/.bashrc
    echo 'export PATH="$N64_INST/bin:$PATH"' >> ~/.bashrc
    echo "N64_INST wurde dauerhaft in ~/.bashrc eingetragen."
fi

echo "=== [3/7] libdragon prüfen, bauen & installieren ==="
LIBDRAGON_PATH="$SCRIPT_DIR/$LIBDRAGON_DIR"
sync_repo "$LIBDRAGON_REPO_URL" "$LIBDRAGON_BRANCH" "$LIBDRAGON_PATH" "$LIBDRAGON_DIR"
cd "$LIBDRAGON_PATH"

if [[ "$REBUILD_TOOLCHAIN" == true || ! -f "$N64_INST/bin/mips64-elf-gcc.exe" ]]; then
    if [[ "$REBUILD_TOOLCHAIN" == true ]]; then
        echo "--rebuild-toolchain aktiv: Baue MIPS64-Toolchain komplett neu..."
    else
        echo "MIPS64-Toolchain nicht gefunden. Starte Erst-Build (ca. 15-30 Min.)..."
    fi

    if [[ -f "./tools/build-toolchain.sh" ]]; then
        git checkout -- ./tools/build-toolchain.sh 2>/dev/null || true
        sed -i 's/^GMP_V=.*/GMP_V=""/; s/^MPC_V=.*/MPC_V=""/; s/^MPFR_V=.*/MPFR_V=""/' ./tools/build-toolchain.sh
        rm -rf ./toolchain/gcc-*/gmp ./toolchain/gcc-*/mpfr ./toolchain/gcc-*/mpc 2>/dev/null || true

        chmod +x ./tools/build-toolchain.sh
        ./tools/build-toolchain.sh
    else
        echo "FEHLER: './tools/build-toolchain.sh' nicht gefunden!"
        exit 1
    fi
else
    echo "MIPS64-Toolchain bereits installiert (nutze --rebuild-toolchain zum Erzwingen eines Neubaus)."
fi

if [[ -f "./tools/n64sym/n64sym.cpp" ]]; then
    git checkout -- ./tools/n64sym/n64sym.cpp 2>/dev/null || true
    if grep -q "assert(!a.frames.empty());" "./tools/n64sym/n64sym.cpp"; then
        echo "Wende GCC-16-Kompatibilitätspatch für n64sym.cpp an..."
        sed -i 's/assert(!a.frames.empty());/if (a.frames.empty()) break;/g' ./tools/n64sym/n64sym.cpp
    fi
fi

echo "Kompiliere und installiere libdragon & Host-Tools..."
make -j"$JOBS"
make install
make -C tools -j"$JOBS"
make -C tools install

if [[ "$WITH_TINY3D" == true ]]; then
    echo "=== [4/7] tiny3d prüfen, bauen & installieren ==="
    TINY3D_PATH="$SCRIPT_DIR/$TINY3D_DIR"
    sync_repo "$TINY3D_REPO_URL" "$TINY3D_BRANCH" "$TINY3D_PATH" "$TINY3D_DIR"
    cd "$TINY3D_PATH"
    echo "Kompiliere und installiere tiny3d & gltf_importer..."
    make -j"$JOBS"
    make install
    make -C tools/gltf_importer -j"$JOBS"
    make -C tools/gltf_importer install || install -Cv -m 0755 tools/gltf_importer/gltf_to_t3d.exe "$N64_INST/bin/"
else
    echo "=== [4/7] tiny3d übersprungen (--no-tiny3d) ==="
fi
echo "=== [5/7] OpenLara64 Repository prüfen, klonen oder aktualisieren ==="
PROJECT_DIR="$SCRIPT_DIR/$OPENLARA_DIR"

if [[ ! -d "$PROJECT_DIR" ]]; then
    echo "Ordner '$OPENLARA_DIR' nicht gefunden. Klone Repository..."
    git clone "$OPENLARA_REPO_URL" "$PROJECT_DIR"
else
    echo "Ordner '$OPENLARA_DIR' gefunden. Prüfe auf Updates..."
    if [[ ! -d "$PROJECT_DIR/.git" ]]; then
        echo "FEHLER: '$PROJECT_DIR' existiert, ist aber kein Git-Repository!"
        exit 1
    fi
    git -C "$PROJECT_DIR" fetch origin
    LOCAL_HASH=$(git -C "$PROJECT_DIR" rev-parse HEAD)
    REMOTE_HASH=$(git -C "$PROJECT_DIR" rev-parse @{u} 2>/dev/null || echo "$LOCAL_HASH")
    if [[ "$LOCAL_HASH" != "$REMOTE_HASH" ]]; then
        echo "Neue Version für OpenLara64 gefunden! Aktualisiere..."
        git -C "$PROJECT_DIR" checkout -- tools/n64_magma/strip_phd.c 2>/dev/null || true
        git -C "$PROJECT_DIR" pull --ff-only
    else
        echo "OpenLara64 ist bereits auf dem neuesten Stand ($LOCAL_HASH)."
    fi
fi

echo "=== [6/7] Spieledaten prüfen, lokal suchen, herunterladen oder bereitstellen ==="
GAMEDATA_DIR="$PROJECT_DIR/gamedata"

extract_or_copy_tr1() {
    local src_dir="$1"
    local dest_dir="$2"
    mkdir -p "$dest_dir"

    # Fall 1: Steam/GOG-Installation mit game.gog
    local gog_bin=""
    for candidate in "$src_dir/game.gog" "$src_dir/GAME.GOG" "$src_dir/TOMBRAID/game.gog" "$src_dir/TOMBRAID/GAME.GOG"; do
        if [[ -f "$candidate" ]]; then
            gog_bin="$candidate"
            break
        fi
    done

    if [[ -n "$gog_bin" ]]; then
        echo "Steam/GOG game.gog gefunden ($gog_bin). Entpacke Spieledaten & kopiere MP3-Tracks..."
        local bin_dir
        bin_dir="$(dirname "$gog_bin")"

        # 1. game.gog entpacken (damit TOMBENG/DATA und TOMBENG/FMV entstehen)
        if ! 7z x "$gog_bin" -o"$dest_dir" -y >/dev/null 2>&1; then
            echo "RAW-CD-Image erkannt (BIN/CUE). Konvertiere Sektoren in temporäres ISO..."
            local tmp_iso="$SCRIPT_DIR/tr1_converted.iso"
            python3 -c '
import sys
src, dst = sys.argv[1], sys.argv[2]
with open(src, "rb") as f_in, open(dst, "wb") as f_out:
    while True:
        sector = f_in.read(2352)
        if len(sector) < 2352:
            break
        offset = 24 if sector[15] == 2 else 16
        f_out.write(sector[offset:offset+2048])
' "$gog_bin" "$tmp_iso"

            if ! 7z x "$tmp_iso" -o"$dest_dir" -y >/dev/null 2>&1; then
                rm -f "$tmp_iso"
                return 1
            fi
            rm -f "$tmp_iso"
        fi

        # 2. Alle .mp3-Tracks direkt nach gamedata/ kopieren
        find "$src_dir" -maxdepth 2 -type f -iname "*.mp3" -exec cp -f {} "$dest_dir/" \;
        return 0

    fi

    # Fall 2: Lose Ordner (DATA / FMV / TOMBENG) direkt vorhanden
    if [[ -d "$src_dir/DATA" || -d "$src_dir/data" || -d "$src_dir/TOMBENG" ]]; then
        echo "Kopiere lose Spieledaten aus: $src_dir"
        cp -rf "$src_dir"/* "$dest_dir/"
        return 0
    fi

    rmdir "$dest_dir" 2>/dev/null || true
    return 1
}

find_local_tr1_installation() {
    local search_paths=()

    # Hilfsfunktion: Windows-Pfad sauber über cygpath in MSYS2-Pfad umwandeln und zur Liste hinzufügen
    add_win_path() {
        local win_p="$1"
        # Steuerzeichen entfernen und doppelte Backslashes normalisieren
        win_p=$(printf '%s' "$win_p" | tr -d '\r' | sed 's/\\\\/\\/g')
        if [[ -n "$win_p" ]]; then
            local unix_p
            unix_p=$(cygpath -u "$win_p" 2>/dev/null || true)
            if [[ -n "$unix_p" && -d "$unix_p" ]]; then
                search_paths+=("$unix_p")
            fi
        fi
    }

    if command -v reg >/dev/null 2>&1; then
        # ----------------------------------------------------------------------
        # 1. STEAM: Direkt über Uninstall-Key der AppID 224960 (Tomb Raider I)
        # ----------------------------------------------------------------------
        local steam_app_dir
        steam_app_dir=$(reg query "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\Steam App 224960" -v "InstallLocation" 2>/dev/null | grep -i "InstallLocation" | sed -E 's/.*REG_SZ[[:space:]]+//' || true)
        add_win_path "$steam_app_dir"

        # ----------------------------------------------------------------------
        # 2. STEAM: Universell über HKCU SteamPath + libraryfolders.vdf
        # ----------------------------------------------------------------------
        local steam_root_win
        steam_root_win=$(reg query "HKCU\\Software\\Valve\\Steam" -v "SteamPath" 2>/dev/null | grep -i "SteamPath" | sed -E 's/.*REG_SZ[[:space:]]+//' || true)
        if [[ -n "$steam_root_win" ]]; then
            local steam_root_unix
            steam_root_unix=$(cygpath -u "$steam_root_win" 2>/dev/null || true)
            
            # Hauptbibliothek + alle weiteren Laufwerke aus libraryfolders.vdf auslesen
            local steam_libs=("$steam_root_unix")
            local vdf="$steam_root_unix/steamapps/libraryfolders.vdf"
            if [[ -f "$vdf" ]]; then
                while IFS= read -r lib_path; do
                    local u_lib
                    u_lib=$(cygpath -u "$lib_path" 2>/dev/null || true)
                    [[ -n "$u_lib" ]] && steam_libs+=("$u_lib")
                done < <(grep -oE '"path"[[:space:]]+"[^"]+"' "$vdf" | sed -E 's/"path"[[:space:]]+"([^"]+)"/\1/')
            fi

            for lib in "${steam_libs[@]}"; do
                add_win_path "$lib/steamapps/common/Tomb Raider (I)"
                add_win_path "$lib/steamapps/common/Tomb Raider 1"
            done
        fi

        # ----------------------------------------------------------------------
        # 3. GOG: Universelle Suche über alle installierten GOG-Games in der Registry
        # ----------------------------------------------------------------------
        for reg_base in "HKLM\\SOFTWARE\\WOW6432Node\\GOG.com\\Games" "HKLM\\SOFTWARE\\GOG.com\\Games"; do
            while IFS= read -r game_key; do
                game_key=$(printf '%s' "$game_key" | tr -d '\r')
                [[ -z "$game_key" ]] && continue
                
                # Prüfen, ob GameName oder GameID zu Tomb Raider 1 passt
                local game_info
                game_info=$(reg query "$game_key" 2>/dev/null || true)
                if printf '%s' "$game_info" | grep -qiE "Tomb Raider 1|Tomb Raider \(I\)|1207658924"; then
                    local gog_path
                    gog_path=$(printf '%s\n' "$game_info" | grep -iE "^[[:space:]]*path[[:space:]]+REG_SZ" | sed -E 's/.*REG_SZ[[:space:]]+//' || true)
                    add_win_path "$gog_path"
                fi
            done < <(reg query "$reg_base" 2>/dev/null | grep -i "GOG.com\\\\Games\\\\" || true)
        done
    fi

    # Gefundene Pfade (ohne Duplikate) prüfen und Spieledaten übernehmen
    local checked=""
    for p in "${search_paths[@]}"; do
        [[ "$checked" == *"|$p|"* ]] && continue
        checked="$checked|$p|"

        echo "Lokale Installation über Registry gefunden: $p"
        if extract_or_copy_tr1 "$p" "$GAMEDATA_DIR"; then
            return 0
        fi
    done

    return 1
}

if [[ ! -d "$GAMEDATA_DIR" || -z "$(ls -A "$GAMEDATA_DIR" 2>/dev/null)" ]]; then
    # 1. Priorität: Download-URL (falls eingetragen)
    if [[ -n "${GAMEDATA_TAR_URL:-}" && "$GAMEDATA_TAR_URL" != *"deine-url-hier"* && "$GAMEDATA_TAR_URL" != *"deine-download-url"* ]]; then
        ARCHIVE_TMP="$SCRIPT_DIR/gamedata_download.tar.gz"
        echo "Download-URL konfiguriert. Lade Spieledaten herunter von: $GAMEDATA_TAR_URL"
        curl -fL --progress-bar "$GAMEDATA_TAR_URL" -o "$ARCHIVE_TMP"
        echo "Entpacke Archiv nach $PROJECT_DIR..."
        tar -xzf "$ARCHIVE_TMP" -C "$PROJECT_DIR"
        rm -f "$ARCHIVE_TMP"

        if [[ ! -d "$GAMEDATA_DIR" ]]; then
            echo "FEHLER: Nach dem Entpacken wurde kein Ordner '$GAMEDATA_DIR' gefunden!" >&2
            exit 1
        fi

    # 2. Priorität: Lokale Steam- oder GOG-Installation suchen
    elif echo "Keine Download-URL hinterlegt. Suche nach lokaler Steam- oder GOG-Installation..." && find_local_tr1_installation; then
        echo "Spieledaten erfolgreich aus lokaler Installation übernommen!"

    # 3. Priorität: Manuelle Aufforderung
    else
        mkdir -p "$GAMEDATA_DIR"
        echo ""
        echo "=================================================================="
        echo " MANUELLE SPIELEDATEN ERFORDERLICH"
        echo "=================================================================="
        echo " Es ist keine Download-URL hinterlegt und es wurde keine lokale"
        echo " Steam- oder GOG-Installation von Tomb Raider 1 gefunden."
        echo " Der Zielordner wurde bereits für dich angelegt:"
        echo ""
        echo "   $GAMEDATA_DIR"
        echo ""
        echo " Bitte kopiere jetzt deine Tomb Raider 1 Spieledaten (z. B. die"
        echo " Ordner DATA, FMV und die MP3-Tracks) in diesen Ordner."
        echo "=================================================================="
        while true; do
            read -rp " Drücke [ENTER], sobald die Dateien kopiert wurden... "
            if [[ -n "$(ls -A "$GAMEDATA_DIR" 2>/dev/null)" ]]; then
                echo "Spieledaten gefunden! Fahre mit dem Build fort..."
                break
            else
                echo "HINWEIS: Der Ordner '$GAMEDATA_DIR' ist noch leer!"
                echo "Bitte kopiere zuerst die Dateien hinein und drücke dann erneut [ENTER]."
            fi
        done
    fi
else
    echo "Ordner '$GAMEDATA_DIR' ist bereits vorhanden – überspringe Download/Suche/Abfrage."
fi


# Ordnerstruktur für OpenLara64 sicherstellen (TOMBENG/DATA & TOMBENG/FMV)
if [[ -d "$GAMEDATA_DIR/DATA" && ! -d "$GAMEDATA_DIR/TOMBENG/DATA" ]]; then
    mkdir -p "$GAMEDATA_DIR/TOMBENG"
    mv "$GAMEDATA_DIR/DATA" "$GAMEDATA_DIR/TOMBENG/"
    [[ -d "$GAMEDATA_DIR/FMV" ]] && mv "$GAMEDATA_DIR/FMV" "$GAMEDATA_DIR/TOMBENG/"
fi

# Dateinamen in TOMBENG/DATA in Kleinschreibung bringen (wichtig für GNU Make)
DATA_PATH="$GAMEDATA_DIR/TOMBENG/DATA"
if [[ -d "$DATA_PATH" ]]; then
    cd "$DATA_PATH"
    for f in *; do
        lower=$(printf '%s' "$f" | tr '[:upper:]' '[:lower:]')
        if [[ "$f" != "$lower" ]]; then
            mv "$f" "$f.tmp" && mv "$f.tmp" "$lower"
        fi
    done
fi

# Nicht benötigte DOS-Setup-/Programmdateien aus gamedata entfernen
echo "Bereinige nicht benötigte Dateien im gamedata-Ordner..."
if [[ -d "$GAMEDATA_DIR" ]]; then
    shopt -s nocasematch nullglob
    for item in "$GAMEDATA_DIR"/*; do
        base="$(basename "$item")"
        case "$base" in
            TOMBENG|*.mp3|*.ogg)
                # Diese Dateien/Ordner behalten
                ;;
            *)
                rm -rf "$item"
                ;;
        esac
    done

    if [[ -d "$GAMEDATA_DIR/TOMBENG" ]]; then
        for subitem in "$GAMEDATA_DIR/TOMBENG"/*; do
            subbase="$(basename "$subitem")"
            case "$subbase" in
                DATA|FMV)
                    # Diese Unterordner behalten
                    ;;
                *)
                    rm -rf "$subitem"
                    ;;
            esac
        done
    fi
    shopt -u nocasematch nullglob
fi

# Automatische Prüfung auf Unfinished Business Add-on Dateien
HAS_UB_FILES=false
if [[ -f "$DATA_PATH/egypt.phd" && -f "$DATA_PATH/cat.phd" && -f "$DATA_PATH/end.phd" && -f "$DATA_PATH/end2.phd" ]]; then
    HAS_UB_FILES=true
fi

if [[ "$BUILD_UB" == "auto" ]]; then
    if [[ "$HAS_UB_FILES" == true ]]; then
        echo "Unfinished Business Spieledaten erkannt – aktiviere Add-on Build automatisch."
        BUILD_UB=true
    else
        echo "Keine Unfinished Business Spieledaten gefunden – überspringe Add-on Build."
        BUILD_UB=false
    fi
elif [[ "$BUILD_UB" == true && "$HAS_UB_FILES" == false ]]; then
    echo "WARNUNG: --ub wurde angegeben, aber es fehlen Add-on Dateien (egypt.phd, cat.phd, end.phd, end2.phd)."
    echo "Überspringe Unfinished Business Build, um Fehler zu vermeiden."
    BUILD_UB=false
fi

echo "=== [7/7] OpenLara64 ROM kompilieren ==="
cd "$PROJECT_DIR"

# Workaround für GCC -Werror Warnung in strip_phd.c
if [[ -f "tools/n64_magma/strip_phd.c" ]] && ! grep -q "(void)kept_tile_bytes;" "tools/n64_magma/strip_phd.c"; then
    sed -i 's/size_t kept_tile_bytes = 0;/size_t kept_tile_bytes = 0;\n    (void)kept_tile_bytes;/' tools/n64_magma/strip_phd.c
fi

N64_DIR="$PROJECT_DIR/n64_magma"
cd "$N64_DIR"
export ASSET_ROOT="$DATA_PATH"

if [[ -f "$N64_INST/bin/n64sym.exe" ]]; then
    mv -f "$N64_INST/bin/n64sym.exe" "$N64_INST/bin/n64sym.exe.disabled"
fi
cat << 'EOF' > "$N64_INST/bin/n64sym"
#!/bin/sh
for last; do true; done
: > "$last"
EOF
chmod +x "$N64_INST/bin/n64sym"

echo "Kompiliere Hauptspiel (openlara-n64.z64)..."
./docker-entrypoint.sh -j"$JOBS"
if [[ ! -f "$N64_DIR/openlara-n64.z64" ]]; then
    ./docker-entrypoint.sh -j1
fi

if [[ "$BUILD_UB" == true ]]; then
    echo "Kompiliere Unfinished Business (openlara-ub-n64.z64)..."
    ./docker-entrypoint.sh UB=1 N64SYM=true -j"$JOBS"
    if [[ ! -f "$N64_DIR/openlara-ub-n64.z64" ]]; then
        ./docker-entrypoint.sh UB=1 N64SYM=true -j1
    fi
fi

echo "=================================================================="
echo " FERTIG! Dein(e) ROM(s) liegen unter:"
echo " - $N64_DIR/openlara-n64.z64"
[[ "$BUILD_UB" == true ]] && echo " - $N64_DIR/openlara-ub-n64.z64"
echo "=================================================================="
