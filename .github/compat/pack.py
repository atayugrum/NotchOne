"""Packs a build-for-testing result, with the Swift Testing it was built against, for older systems.

usage: pack.py <Build/Products> <out.tar.gz>
"""
import pathlib
import shutil
import subprocess
import sys

products, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]).resolve()
developer = subprocess.run(["xcode-select", "-p"], capture_output=True, text=True, check=True).stdout.strip()
platform = pathlib.Path(developer) / "Platforms/MacOSX.platform/Developer"
for framework in platform.glob("Library/Frameworks/*Testing*.framework"):
    if framework.name == "Testing.framework" or framework.name.startswith("_Testing_"):
        shutil.copytree(framework, products / "Debug" / framework.name, symlinks=True, dirs_exist_ok=True)
shutil.copy2(platform / "usr/lib/lib_TestingInterop.dylib", products / "Debug")

subprocess.run(["tar", "-czf", str(out), "-C", str(products), "Debug"], check=True)
print(out, round(out.stat().st_size / 1e6), "MB")
