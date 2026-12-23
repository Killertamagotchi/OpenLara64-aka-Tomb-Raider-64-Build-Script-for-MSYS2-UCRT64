#!/usr/bin/env bash
export LANG="en_US.UTF-8"
export LC_ALL="en_US.UTF-8"
set -euo pipefail

# ==============================================================================
# CONFIGURATION (Adjust your settings & URLs here)
# ==============================================================================
# 1. libdragon & tiny3d Configuration
LIBDRAGON_REPO_URL="https://github.com/n64brew/realitydevkit"
LIBDRAGON_BRANCH="main"                                
LIBDRAGON_DIR="libdragon"                                

TINY3D_REPO_URL="https://github.com/HailToDodongo/tiny3d.git"
TINY3D_BRANCH="main"                                     
TINY3D_DIR="tiny3d"                                       

INSTALL_PREFIX="/opt/libdragon"                           # Target directory for N64_INST

# Cleanup switch:
# true  = Deletes the temporary 'toolchain' build folder after successful installation (saves >1 GB)
# false = Keeps the folder for faster future rebuilds
CLEAN_TOOLCHAIN=true

# 2. OpenLara64 & Game Data Configuration
OPENLARA_REPO_URL="https://github.com/daevangelion/OpenLara64.git"
OPENLARA_DIR="OpenLara64"

# Download URL to your .tar.gz archive (must contain the "gamedata" folder)
# Example: GAMEDATA_TAR_URL="https://your-download-url.xyz/gamedata.tar.gz"
GAMEDATA_TAR_URL=""
# ==============================================================================

REBUILD_TOOLCHAIN=false
WITH_TINY3D=true
BUILD_UB="auto"

for arg in "$@"; do
    case "$arg" in
        --rebuild-toolchain) REBUILD_TOOLCHAIN=true ;;
        --no-tiny3d) WITH_TINY3D=false ;;
        --clean-toolchain) CLEAN_TOOLCHAIN=true ;;
        --keep-toolchain) CLEAN_TOOLCHAIN=false ;;
        --ub) BUILD_UB=true ;;
        --no-ub) BUILD_UB=false ;;
        -h|--help)
            echo "Usage: ./build_openlara64_all_in_one.sh [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --rebuild-toolchain   Forces a complete recompilation of the MIPS64 toolchain"
            echo "  --no-tiny3d           Skips cloning/compiling tiny3d"
            echo "  --clean-toolchain     Deletes the temporary toolchain folder (Default: $CLEAN_TOOLCHAIN)"
            echo "  --keep-toolchain      Keeps the temporary toolchain folder"
            echo "  --ub                  Forces building Unfinished Business"
            echo "  --no-ub               Skips Unfinished Business (even if data is present)"
            echo "  -h, --help            Displays this help message"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg (use --help for help)"
            exit 1
            ;;
    esac
done

if [[ "${MSYSTEM:-}" != "UCRT64" ]]; then
    echo "ERROR: Please run this script inside the 'MSYS2 UCRT64' shell!"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ "$SCRIPT_DIR" == *" "* ]]; then
    echo "ERROR: The path '$SCRIPT_DIR' contains spaces!"
    echo "Please rename the folder (e.g., to 'TombRaider64') and try again."
    exit 1
fi

JOBS="$(nproc)"

sync_repo() {
    local repo_url="$1" branch="$2" target_dir="$3" name="$4"
    if [[ ! -d "$target_dir" ]]; then
        echo "Folder '$name' not found. Cloning repository ($branch)..."
        git clone --recursive -b "$branch" "$repo_url" "$target_dir"
    else
        echo "Folder '$name' found. Checking for updates..."
        if [[ ! -d "$target_dir/.git" ]]; then
            echo "ERROR: '$target_dir' exists, but is not a Git repository!"
            exit 1
        fi
        git -C "$target_dir" fetch origin "$branch"
        local local_hash remote_hash
        local_hash=$(git -C "$target_dir" rev-parse HEAD)
        remote_hash=$(git -C "$target_dir" rev-parse "origin/$branch")
        if [[ "$local_hash" != "$remote_hash" ]]; then
            echo "New version found for '$name'! Updating..."
            git -C "$target_dir" reset --hard HEAD
            git -C "$target_dir" pull origin "$branch"
            git -C "$target_dir" submodule update --init --recursive
        else
            echo "'$name' is already up to date ($local_hash)."
        fi
    fi
}
echo "=== [1/7] Checking, installing, and updating UCRT64 packages ==="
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
pacman -Syu --needed --noconfirm "${PACKAGES[@]}" || true

echo "=== [2/7] Configuring environment variables (N64_INST) ==="
export N64_INST="$INSTALL_PREFIX"
export PATH="$N64_INST/bin:$PATH"
if ! grep -q "export N64_INST=" ~/.bashrc 2>/dev/null; then
    echo "export N64_INST=\"$INSTALL_PREFIX\"" >> ~/.bashrc
    echo 'export PATH="$N64_INST/bin:$PATH"' >> ~/.bashrc
    echo "N64_INST has been permanently added to ~/.bashrc."
fi

echo "=== [3/7] Checking, building & installing libdragon / RDK ==="
LIBDRAGON_PATH="$SCRIPT_DIR/$LIBDRAGON_DIR"
sync_repo "$LIBDRAGON_REPO_URL" "$LIBDRAGON_BRANCH" "$LIBDRAGON_PATH" "$LIBDRAGON_DIR"
cd "$LIBDRAGON_PATH"

if [[ "$REBUILD_TOOLCHAIN" == true || ! -f "$N64_INST/bin/mips64-elf-gcc.exe" ]]; then
    if [[ "$REBUILD_TOOLCHAIN" == true ]]; then
        echo "--rebuild-toolchain active: Rebuilding MIPS64 toolchain from scratch..."
    else
        echo "MIPS64 toolchain not found. Starting initial build (approx. 15-30 mins)..."
    fi

    if [[ -f "./tools/build-toolchain.sh" ]]; then
        git checkout -- ./tools/build-toolchain.sh ./tools/gnumirrors.txt 2>/dev/null || true
        sed -i 's/\r$//' ./tools/build-toolchain.sh ./tools/gnumirrors.txt
        sed -i 's/^GMP_V=.*/GMP_V=""/; s/^MPC_V=.*/MPC_V=""/; s/^MPFR_V=.*/MPFR_V=""/' ./tools/build-toolchain.sh
        rm -rf ./tools/toolchain/gcc-*/gmp ./tools/toolchain/gcc-*/mpfr ./tools/toolchain/gcc-*/mpc 2>/dev/null || true

        chmod +x ./tools/build-toolchain.sh
        (
            cd ./tools
            mkdir -p toolchain
            ./build-toolchain.sh
        )
    else
        echo "ERROR: './tools/build-toolchain.sh' not found!"
        exit 1
    fi
else
    echo "MIPS64 toolchain already installed (use --rebuild-toolchain to force a rebuild)."
fi

if [[ -f "./tools/n64sym/n64sym.cpp" ]]; then
    git checkout -- ./tools/n64sym/n64sym.cpp 2>/dev/null || true
    if grep -q "assert(!a.frames.empty());" "./tools/n64sym/n64sym.cpp"; then
        echo "Applying GCC-16 compatibility patch for n64sym.cpp..."
        sed -i 's/assert(!a.frames.empty());/if (a.frames.empty()) break;/g' ./tools/n64sym/n64sym.cpp
    fi
fi

echo "Compiling and installing libdragon/RDK & host tools..."
make -j"$JOBS"
make install
make -C tools -j"$JOBS"
make -C tools install

if [[ "$WITH_TINY3D" == true ]]; then
    echo "=== [4/7] Checking, building & installing tiny3d ==="
    TINY3D_PATH="$SCRIPT_DIR/$TINY3D_DIR"
    sync_repo "$TINY3D_REPO_URL" "$TINY3D_BRANCH" "$TINY3D_PATH" "$TINY3D_DIR"
    cd "$TINY3D_PATH"
    echo "Compiling and installing tiny3d & gltf_importer..."
    make -j"$JOBS"
    make install
    make -C tools/gltf_importer -j"$JOBS"
    make -C tools/gltf_importer install || install -Cv -m 0755 tools/gltf_importer/gltf_to_t3d.exe "$N64_INST/bin/"
else
    echo "=== [4/7] Skipping tiny3d (--no-tiny3d) ==="
fi

# Clean up temporary toolchain build files immediately
cd "$SCRIPT_DIR"
if [[ "$CLEAN_TOOLCHAIN" == true ]]; then
    for dir in "$LIBDRAGON_PATH/toolchain" "$LIBDRAGON_PATH/tools/toolchain"; do
        if [[ -d "$dir" ]]; then
            echo "CLEAN_TOOLCHAIN active: Deleting temporary build folder '$dir'..."
            rm -rf "$dir"
        fi
    done
else
    echo "CLEAN_TOOLCHAIN disabled: Temporary toolchain folder will be kept."
fi
echo "=== [5/7] Checking, cloning, or updating OpenLara64 repository ==="
PROJECT_DIR="$SCRIPT_DIR/$OPENLARA_DIR"

if [[ ! -d "$PROJECT_DIR" ]]; then
    echo "Folder '$OPENLARA_DIR' not found. Cloning repository..."
    git clone "$OPENLARA_REPO_URL" "$PROJECT_DIR"
else
    echo "Folder '$OPENLARA_DIR' found. Checking for updates..."
    if [[ ! -d "$PROJECT_DIR/.git" ]]; then
        echo "ERROR: '$PROJECT_DIR' exists, but is not a Git repository!"
        exit 1
    fi
    git -C "$PROJECT_DIR" fetch origin
    LOCAL_HASH=$(git -C "$PROJECT_DIR" rev-parse HEAD)
    REMOTE_HASH=$(git -C "$PROJECT_DIR" rev-parse @{u} 2>/dev/null || echo "$LOCAL_HASH")
    if [[ "$LOCAL_HASH" != "$REMOTE_HASH" ]]; then
        echo "New version found for OpenLara64! Updating..."
        git -C "$PROJECT_DIR" checkout -- tools/n64_magma/strip_phd.c 2>/dev/null || true
        git -C "$PROJECT_DIR" pull --ff-only
    else
        echo "OpenLara64 is already up to date ($LOCAL_HASH)."
    fi
fi

echo "=== [6/7] Checking, locating locally, downloading, or providing game data ==="
GAMEDATA_DIR="$PROJECT_DIR/gamedata"

extract_or_copy_tr1() {
    local src_dir="$1"
    local dest_dir="$2"
    mkdir -p "$dest_dir"

    local gog_bin=""
    for candidate in "$src_dir/game.gog" "$src_dir/GAME.GOG" "$src_dir/TOMBRAID/game.gog" "$src_dir/TOMBRAID/GAME.GOG"; do
        if [[ -f "$candidate" ]]; then
            gog_bin="$candidate"
            break
        fi
    done

    if [[ -n "$gog_bin" ]]; then
        echo "Steam/GOG game.gog found ($gog_bin). Extracting game data & copying MP3 tracks..."
        local bin_dir
        bin_dir="$(dirname "$gog_bin")"

        if ! 7z x "$gog_bin" -o"$dest_dir" -y >/dev/null 2>&1; then
            echo "RAW CD image detected (BIN/CUE). Converting sectors to temporary ISO..."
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

        find "$src_dir" -maxdepth 2 -type f -iname "*.mp3" -exec cp -f {} "$dest_dir/" \;
        return 0
    fi

    if [[ -d "$src_dir/DATA" || -d "$src_dir/data" || -d "$src_dir/TOMBENG" ]]; then
        echo "Copying loose game data from: $src_dir"
        cp -rf "$src_dir"/* "$dest_dir/"
        return 0
    fi

    rmdir "$dest_dir" 2>/dev/null || true
    return 1
}

find_local_tr1_installation() {
    local search_paths=()

    add_win_path() {
        local win_p="$1"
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
        local steam_app_dir
        steam_app_dir=$(reg query "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\Steam App 224960" -v "InstallLocation" 2>/dev/null | grep -i "InstallLocation" | sed -E 's/.*REG_SZ[[:space:]]+//' || true)
        add_win_path "$steam_app_dir"

        local steam_root_win
        steam_root_win=$(reg query "HKCU\\Software\\Valve\\Steam" -v "SteamPath" 2>/dev/null | grep -i "SteamPath" | sed -E 's/.*REG_SZ[[:space:]]+//' || true)
        if [[ -n "$steam_root_win" ]]; then
            local steam_root_unix
            steam_root_unix=$(cygpath -u "$steam_root_win" 2>/dev/null || true)
            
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

        for reg_base in "HKLM\\SOFTWARE\\WOW6432Node\\GOG.com\\Games" "HKLM\\SOFTWARE\\GOG.com\\Games"; do
            while IFS= read -r game_key; do
                game_key=$(printf '%s' "$game_key" | tr -d '\r')
                [[ -z "$game_key" ]] && continue
                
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

    local checked=""
    for p in "${search_paths[@]}"; do
        [[ "$checked" == *"|$p|"* ]] && continue
        checked="$checked|$p|"

        echo "Local installation found via registry: $p"
        if extract_or_copy_tr1 "$p" "$GAMEDATA_DIR"; then
            return 0
        fi
    done

    return 1
}
if [[ ! -d "$GAMEDATA_DIR" || -z "$(ls -A "$GAMEDATA_DIR" 2>/dev/null)" ]]; then
    if [[ -n "${GAMEDATA_TAR_URL:-}" && "$GAMEDATA_TAR_URL" != *"your-url-here"* && "$GAMEDATA_TAR_URL" != *"your-download-url"* ]]; then
        ARCHIVE_TMP="$SCRIPT_DIR/gamedata_download.tar.gz"
        echo "Download URL configured. Downloading game data from: $GAMEDATA_TAR_URL"
        curl -fL --progress-bar "$GAMEDATA_TAR_URL" -o "$ARCHIVE_TMP"
        echo "Extracting archive to $PROJECT_DIR..."
        tar -xzf "$ARCHIVE_TMP" -C "$PROJECT_DIR"
        rm -f "$ARCHIVE_TMP"

        if [[ ! -d "$GAMEDATA_DIR" ]]; then
            echo "ERROR: No '$GAMEDATA_DIR' folder was found after extraction!" >&2
            exit 1
        fi
    elif echo "No download URL provided. Searching for local Steam or GOG installation..." && find_local_tr1_installation; then
        echo "Game data successfully imported from local installation!"
    else
        mkdir -p "$GAMEDATA_DIR"
        echo ""
        echo "=================================================================="
        echo " MANUAL GAME DATA REQUIRED"
        echo "=================================================================="
        echo " No download URL is configured, and no local Steam or GOG"
        echo " installation of Tomb Raider 1 was found."
        echo " The target folder has already been created for you:"
        echo ""
        echo "   $GAMEDATA_DIR"
        echo ""
        echo " Please copy your Tomb Raider 1 game files (e.g., the DATA and"
        echo " FMV folders, as well as the MP3 tracks) into this folder now."
        echo "=================================================================="
        while true; do
            read -rp " Press [ENTER] once the files have been copied... "
            if [[ -n "$(ls -A "$GAMEDATA_DIR" 2>/dev/null)" ]]; then
                echo "Game data found! Continuing with the build..."
                break
            else
                echo "NOTE: The folder '$GAMEDATA_DIR' is still empty!"
                echo "Please copy the files into the folder first and then press [ENTER] again."
            fi
        done
    fi
else
    echo "Folder '$GAMEDATA_DIR' already exists – skipping download/search/prompt."
fi

if [[ -d "$GAMEDATA_DIR/DATA" && ! -d "$GAMEDATA_DIR/TOMBENG/DATA" ]]; then
    mkdir -p "$GAMEDATA_DIR/TOMBENG"
    mv "$GAMEDATA_DIR/DATA" "$GAMEDATA_DIR/TOMBENG/"
    [[ -d "$GAMEDATA_DIR/FMV" ]] && mv "$GAMEDATA_DIR/FMV" "$GAMEDATA_DIR/TOMBENG/"
fi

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

echo "Cleaning up unnecessary files in the gamedata folder..."
if [[ -d "$GAMEDATA_DIR" ]]; then
    shopt -s nocasematch nullglob
    for item in "$GAMEDATA_DIR"/*; do
        base="$(basename "$item")"
        case "$base" in
            TOMBENG|*.mp3|*.ogg)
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
                    ;;
                *)
                    rm -rf "$subitem"
                    ;;
            esac
        done
    fi
    shopt -u nocasematch nullglob
fi

HAS_UB_FILES=false
if [[ -f "$DATA_PATH/egypt.phd" && -f "$DATA_PATH/cat.phd" && -f "$DATA_PATH/end.phd" && -f "$DATA_PATH/end2.phd" ]]; then
    HAS_UB_FILES=true
fi

if [[ "$BUILD_UB" == "auto" ]]; then
    if [[ "$HAS_UB_FILES" == true ]]; then
        echo "Unfinished Business game data detected – automatically enabling add-on build."
        BUILD_UB=true
    else
        echo "No Unfinished Business game data found – skipping add-on build."
        BUILD_UB=false
    fi
elif [[ "$BUILD_UB" == true && "$HAS_UB_FILES" == false ]]; then
    echo "WARNING: --ub was specified, but add-on files are missing (egypt.phd, cat.phd, end.phd, end2.phd)."
    echo "Skipping Unfinished Business build to avoid errors."
    BUILD_UB=false
fi

echo "=== [7/7] Compiling OpenLara64 ROM ==="
cd "$PROJECT_DIR"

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

echo "Compiling main game (openlara-n64.z64)..."
./docker-entrypoint.sh -j"$JOBS"
if [[ ! -f "$N64_DIR/openlara-n64.z64" ]]; then
    ./docker-entrypoint.sh -j1
fi

if [[ "$BUILD_UB" == true ]]; then
    echo "Compiling Unfinished Business (openlara-ub-n64.z64)..."
    ./docker-entrypoint.sh UB=1 N64SYM=true -j"$JOBS"
    if [[ ! -f "$N64_DIR/openlara-ub-n64.z64" ]]; then
        ./docker-entrypoint.sh UB=1 N64SYM=true -j1
    fi
fi

echo "=================================================================="
echo " DONE! Your ROM(s) can be found at:"
echo " - $N64_DIR/openlara-n64.z64"
[[ "$BUILD_UB" == true ]] && echo " - $N64_DIR/openlara-ub-n64.z64"
echo "=================================================================="
