#!/bin/sh
# Configure a drive-local environment and conda shims for Windows under Git Bash.
# Run once before creating the conda environment so Makefile and README commands match macOS.
#
#   tools/windows_env.sh /d/tools/Godot_v4.7-stable_win64.exe [cache_dir]  # default .tools/cache
#   . .tools/windows.env
#   micromamba create -y -p "$PWD/.tools/env" -f environment.yml
#
# Generated files:
#   .tools/windows.env     Sets TMP, caches, PATH, and GODOT for the current shell only.
#   .tools/env/bin/python  UTF-8 wrapper setting conda, GDAL, and PROJ variables for python.exe.
#   .tools/env/bin/python3 Identical wrapper named python3 so tools avoid the Store stub.
#   .tools/env/bin/make    Wrapper forwarding to Library/bin/make.exe.
#
# tools/godot.sh and tools/validate.sh source .tools/windows.env automatically. Source it
# manually before running interactive commands such as make play or make bench.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
env=$root/.tools/env
godot=${1:-}
cache=${2:-$root/.tools/cache}
[ -z "$godot" ] && [ -r "$root/.tools/godot_exe" ] && godot=$(cat "$root/.tools/godot_exe")
[ -n "$godot" ] && [ -e "$godot" ] || { echo "usage: tools/windows_env.sh <Godot_v4.7-stable_win64.exe> [cache_dir]" >&2; exit 1; }
godot=$(cd "$(dirname "$godot")" && pwd)/$(basename "$godot")
mkdir -p "$cache" "$env/bin"
cache=$(cd "$cache" && pwd)
printf '%s\n' "$godot" >"$root/.tools/godot_exe"
w=$(cygpath -w "$cache")

for d in tmp appdata localappdata home mpl proj xdg/cache xdg/state xdg/data pip mamba/root mamba/pkgs shaders; do
	mkdir -p "$cache/$d"
done

cat >"$root/.tools/windows.env" <<ENV
# Written by tools/windows_env.sh. Source it: keeps this shell's processes off the system drive.
# Temp files, and the caches of Python, GDAL, PROJ, Matplotlib, micromamba and pip:
export TMP='$w\\tmp' TEMP='$w\\tmp' TMPDIR='$cache/tmp' CPL_TMPDIR='$w\\tmp'
export MPLCONFIGDIR='$w\\mpl' PROJ_USER_WRITABLE_DIRECTORY='$w\\proj' PIP_CACHE_DIR='$w\\pip'
export MAMBA_ROOT_PREFIX='$w\\mamba\\root' CONDA_PKGS_DIRS='$w\\mamba\\pkgs'
export XDG_CACHE_HOME='$w\\xdg\\cache' XDG_STATE_HOME='$w\\xdg\\state' XDG_DATA_HOME='$w\\xdg\\data'
# Godot's user:// (settings, best times, logs, pipeline cache) is under APPDATA, its cache under LOCALAPPDATA,
# and NVIDIA's GL and Vulkan shader cache goes here because the driver ignores LOCALAPPDATA.
: "\${SKIATTLE_USER_APPDATA:=\$APPDATA}"; : "\${SKIATTLE_USER_HOME:=\$HOME}"
export SKIATTLE_USER_APPDATA SKIATTLE_USER_HOME
export APPDATA='$w\\appdata' LOCALAPPDATA='$w\\localappdata' __GL_SHADER_DISK_CACHE_PATH='$w\\shaders'
# Anything that writes under the profile (~/.mamba, ~/.conda, ~/.cache, ~/.matplotlib, ~/open3d_data):
export USERPROFILE='$w\\home' HOME='$cache/home'
# With APPDATA and HOME moved, git and gh still read the user's own identity and login, and never prompt:
export GIT_CONFIG_GLOBAL="\$SKIATTLE_USER_HOME/.gitconfig" GH_CONFIG_DIR="\$SKIATTLE_USER_APPDATA\\\\GitHub CLI"
export GH_NO_UPDATE_NOTIFIER=1 GCM_INTERACTIVE=never GIT_TERMINAL_PROMPT=0
: "\${GODOT:=$godot}"; export GODOT
case ":\$PATH:" in *":$env/bin:"*) ;; *) export PATH="$env/bin:\$PATH" ;; esac
ENV

cat >"$env/bin/python" <<'SHIM'
#!/bin/sh
# Written by tools/windows_env.sh. Passes -X utf8 because -I ignores PYTHONUTF8,
# and exports PYTHONUTF8 for child processes that do not pass -X themselves.
# cygpath: under Windows' native make pwd reads D:/..., whose colon breaks the PATH below.
env=$(cd "$(dirname "$0")/.." && cygpath -u "$(pwd)")
. "$env/../windows.env"
PATH="$env:$env/Library/mingw-w64/bin:$env/Library/usr/bin:$env/Library/bin:$env/Scripts:$PATH"
CONDA_PREFIX=$env
GDAL_DATA=$env/Library/share/gdal
PROJ_DATA=$env/Library/share/proj
PROJ_NETWORK=ON
GEOTIFF_CSV=$env/Library/share/epsg_csv
CPL_ZIP_ENCODING=UTF-8
SSL_CERT_FILE=$env/Library/ssl/cacert.pem
PYTHONUTF8=1
export PATH CONDA_PREFIX GDAL_DATA PROJ_DATA PROJ_NETWORK GEOTIFF_CSV CPL_ZIP_ENCODING SSL_CERT_FILE PYTHONUTF8
exec "$env/python.exe" -X utf8 "$@"
SHIM

cat >"$env/bin/make" <<'SHIM'
#!/bin/sh
# Written by tools/windows_env.sh.
exec "$(dirname "$0")/../Library/bin/make.exe" "$@"
SHIM

cp "$env/bin/python" "$env/bin/python3"
chmod +x "$env/bin/python" "$env/bin/python3" "$env/bin/make"
echo "windows_env.sh: wrote $root/.tools/windows.env, with its caches under $cache"
if [ -e "$env/python.exe" ]; then
	"$env/bin/python" -c "import sys, pdal, rasterio, cv2; print('python', sys.version.split()[0], 'utf8', sys.flags.utf8_mode, 'pdal', pdal.__version__, 'rasterio', rasterio.__version__, 'cv2', cv2.__version__)"
else
	echo "windows_env.sh: now . .tools/windows.env, then micromamba create -y -p \"\$PWD/.tools/env\" -f environment.yml"
fi
