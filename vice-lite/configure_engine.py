#!/usr/bin/env python3
"""Configure the upstream Android build without bundling Rockstar game assets."""
import pathlib,re,shutil
root=pathlib.Path("revc-upstream")
app=root/"android/launcher/app"
p=app/"build.gradle"
s=p.read_text()
s,n=re.subn(r'abiFilters\s+"armeabi-v7a",\s*"arm64-v8a"','abiFilters "arm64-v8a"',s)
assert n==1
s=s.replace('applicationId "com.revc.game"','applicationId "com.gtarus.vicelite"')
s=re.sub(r'versionCode\s+\d+','versionCode 1',s,count=1)
s=re.sub(r'versionName\s+"[^"]+"','versionName "0.1.0-engine"',s,count=1)
s=s.replace('buildConfigField "boolean", "IS_LONG_NIGHT_EDITION", "false"', 'buildConfigField "boolean", "IS_LONG_NIGHT_EDITION", "false"\n        buildConfigField "String", "GAME_FOLDER_NAME", \'"GTArusVice"\'')
p.write_text(s)
p=app/"src/main/res/values/strings.xml"
s=p.read_text();s=s.replace('name="app_name">reVC<','name="app_name">GTArus Vice Lite<');p.write_text(s)
assets=app/"src/main/assets"
assets.mkdir(parents=True,exist_ok=True)
if (root/"LICENSE.md").exists():shutil.copy2(root/"LICENSE.md",assets/"reVC-LICENSE.md")
(assets/"GTArus-credits.txt").write_text("Engine base: reVC contributors and codepdbh/revc-android-port-evolved\nhttps://github.com/codepdbh/revc-android-port-evolved\nOriginal game assets are not included. Supply your own classic PC Vice City data.")
print("Configured independent ARM64 engine APK.")

# The pinned librw revision lacks the optional dynamic-resolution API used by this fork.
# Keep the original native resolution; report unsupported scale changes honestly.
p=root/"src/fakerw/fake.cpp"
s=p.read_text()
if "Engine::getRenderScale()" in s:
    s=s.replace("return Engine::getRenderScale();","return 100;")
    s=s.replace("return Engine::setRenderScale(percent);","return percent == 100;")
    p.write_text(s)
    print("librw compatibility: fixed native render scale (100%)")
