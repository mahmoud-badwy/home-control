#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
root="$PWD"
command -v flutter >/dev/null || { echo 'Install Flutter and Android SDK and put flutter on PATH.' >&2; exit 1; }
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
flutter create --platforms=android --org com.homecontrol --project-name home_control --android-language java --no-pub "$temp/generated"
python3 - "$temp/generated" "$root" <<'PY'
from pathlib import Path
import shutil, sys
src, dst = map(Path, sys.argv[1:])
for p in (src / 'android').rglob('*'):
    if p.is_file():
        q = dst / p.relative_to(src)
        if not q.exists():
            q.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(p, q)
if (src / '.metadata').exists() and not (dst / '.metadata').exists():
    shutil.copy2(src / '.metadata', dst / '.metadata')
PY
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk Home_Control.apk
printf 'APK: %s/Home_Control.apk\n' "$root"
