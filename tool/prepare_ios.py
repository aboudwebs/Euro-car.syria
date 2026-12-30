#!/usr/bin/env python3
"""Raise generated iOS app and CocoaPods targets to the ML Kit minimum iOS version."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
podfile = root / "ios" / "Podfile"
project = root / "ios" / "Runner.xcodeproj" / "project.pbxproj"

if not podfile.is_file() or not project.is_file():
    sys.exit("Generated iOS host project is missing; run flutter create --platforms=ios first.")

pod_text = podfile.read_text()
platform_line = "platform :ios, '15.5'"
if re.search(r"^\s*platform\s+:ios,", pod_text, flags=re.MULTILINE):
    pod_text = re.sub(r"^\s*platform\s+:ios,.*$", platform_line, pod_text, count=1, flags=re.MULTILINE)
else:
    pod_text = platform_line + "\n" + pod_text

# CocoaPods applies this to every plugin target, including google_mlkit_commons.
post_install = re.compile(r"(post_install\s+do\s+\|installer\|)(.*?)(^\s*end\s*$)", re.DOTALL | re.MULTILINE)
match = post_install.search(pod_text)
if not match:
    sys.exit("Could not locate Flutter's post_install block in generated Podfile.")
body = match.group(2)
setting = """
    installer.pods_project.targets.each do |target|
      target.build_configurations.each do |config|
        config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.5'
      end
    end
"""
if "IPHONEOS_DEPLOYMENT_TARGET" not in body:
    pod_text = pod_text[:match.start(2)] + body + setting + pod_text[match.end(2):]
podfile.write_text(pod_text)

project_text = project.read_text()
project_text, replacements = re.subn(
    r"IPHONEOS_DEPLOYMENT_TARGET\s*=\s*[^;]+;",
    "IPHONEOS_DEPLOYMENT_TARGET = 15.5;",
    project_text,
)
if replacements == 0:
    sys.exit("No iOS deployment target found in Runner.xcodeproj/project.pbxproj.")
project.write_text(project_text)
print(f"Configured iOS deployment target 15.5 (updated {replacements} Xcode settings).")
