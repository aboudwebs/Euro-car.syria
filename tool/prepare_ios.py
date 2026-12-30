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
lines = pod_text.splitlines(keepends=True)
platform_indexes = [i for i, line in enumerate(lines) if line.lstrip().startswith("platform :ios,")]
if platform_indexes:
    index = platform_indexes[0]
    lines[index] = platform_line + "\n"
else:
    lines.insert(0, platform_line + "\n")

# Flutter's generated Podfile places post_install at the end of the file.
# Insert before its final end so the override applies to every CocoaPods target.
start_indexes = [i for i, line in enumerate(lines) if line.strip().startswith("post_install do |installer|")]
if not start_indexes:
    sys.exit("Could not locate Flutter's post_install block in generated Podfile.")
start = start_indexes[-1]
end_indexes = [i for i, line in enumerate(lines) if i > start and line.strip() == "end"]
if not end_indexes:
    sys.exit("Could not locate the end of Flutter's post_install block.")
end = end_indexes[-1]
body = "".join(lines[start:end])
if "IPHONEOS_DEPLOYMENT_TARGET" not in body:
    lines.insert(end, "  installer.pods_project.targets.each do |target|\n"
                       "    target.build_configurations.each do |config|\n"
                       "      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.5'\n"
                       "    end\n"
                       "  end\n")
podfile.write_text("".join(lines))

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
