#!/usr/bin/env python3
"""Wire the independent coastal scene into the original reVC Android application."""
from pathlib import Path
import shutil
root=Path("revc-upstream")
base=root/"android/launcher/app/src/main/java/com/revc/game"
shutil.copy2("vice-lite/coastal_boot.cpp",root/"src/core/CoastalBoot.cpp")
shutil.copy2("vice-lite/CoastalHud.java",base/"CoastalHud.java")
p=root/"src/skel/sdl2/sdl2.cpp";s=p.read_text()
anchor="int\nmain(int argc, char *argv[])\n{"
assert s.count(anchor)==1
s=s.replace(anchor,"#ifdef ANDROID\nextern int ViceCoastalMain();\n#endif\n"+anchor+"\n#ifdef ANDROID\n    for(int k=1;k<argc;k++) if(strcmp(argv[k], \"--coastal\")==0) return ViceCoastalMain();\n#endif",1)
p.write_text(s)
p=base/"GameActivity.java";s=p.read_text()
anchor="        File gameDir = getGameDir();"
assert s.count(anchor)==1
s=s.replace(anchor,'''        if (!getIntent().getBooleanExtra("classic",false)) {
            mLayout.addView(new CoastalHud(this),
                new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
            return;
        }

'''+anchor,1)
anchor='        return new String[]{"--dir", getGameDir().getAbsolutePath()};'
assert s.count(anchor)==1
s=s.replace(anchor,'''        if (!getIntent().getBooleanExtra("classic",false)) return new String[]{"--coastal"};
'''+anchor,1)
p.write_text(s)
p=root/"android/launcher/app/build.gradle";s=p.read_text();s=s.replace('versionName "0.1.0-engine"','versionName "0.2.0-coastal-test"').replace("versionCode 1\n","versionCode 2\n",1)
p.write_text(s)
print("Integrated offline coastal resource mode and retained classic reVC startup as an optional intent.")
