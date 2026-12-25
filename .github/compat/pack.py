"""Packs a build-for-testing result so an older macOS with an older Xcode can run it.

usage: pack.py <Build/Products> <out.tar.gz>
"""
import pathlib
import plistlib
import shutil
import subprocess
import sys

products, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]).resolve()
[source] = products.glob("*.xctestrun")
run = plistlib.loads(source.read_bytes())

# This diagnostics library belongs to the building Mac's macOS; an older one can't load it.
for name, target in run.items():
    if name == "__xctestrun_metadata__":
        continue
    for key in ("EnvironmentVariables", "TestingEnvironmentVariables"):
        inserted = target[key].get("DYLD_INSERT_LIBRARIES", "").split(":")
        target[key]["DYLD_INSERT_LIBRARIES"] = ":".join(p for p in inserted if p and "libRPAC" not in p)
        if not target[key]["DYLD_INSERT_LIBRARIES"]:
            del target[key]["DYLD_INSERT_LIBRARIES"]
(products / "NotchOne.xctestrun").write_bytes(plistlib.dumps(run))

# The tests call Swift Testing as Xcode 27 has it. Its copy next to the app is found first,
# before the older one in the running Mac's Xcode.
developer = subprocess.run(["xcode-select", "-p"], capture_output=True, text=True, check=True).stdout.strip()
platform = pathlib.Path(developer) / "Platforms/MacOSX.platform/Developer"
for framework in platform.glob("Library/Frameworks/*Testing*.framework"):
    if framework.name == "Testing.framework" or framework.name.startswith("_Testing_"):
        shutil.copytree(framework, products / "Debug" / framework.name, symlinks=True, dirs_exist_ok=True)
shutil.copy2(platform / "usr/lib/lib_TestingInterop.dylib", products / "Debug")

subprocess.run(["tar", "-czf", str(out), "-C", str(products), "NotchOne.xctestrun", "Debug"], check=True)
print(out, round(out.stat().st_size / 1e6), "MB")
